"""Garde ASGI exécutée avant FastAPI : auth jeton/clé, taille réelle du corps, file d'attente."""

from __future__ import annotations

import asyncio
import json
import secrets
from typing import Any, Awaitable, Callable
from urllib.parse import parse_qs

from gateway.tokens import MediaTokenVerifier, parse_bearer_value

ASGIApp = Callable[[dict[str, Any], Callable[[], Awaitable[dict[str, Any]]], Callable[[dict[str, Any]], Awaitable[None]]], Awaitable[None]]


class _PayloadTooLargeError(Exception):
    """Signal interne levé quand le flux entrant dépasse MAX_UPLOAD_BYTES."""


def extract_header_bytes(headers: list[tuple[bytes, bytes]], name: bytes) -> bytes | None:
    target = name.lower()
    for key, value in headers:
        if key.lower() == target:
            return value
    return None


def is_valid_api_key_bytes(candidate: bytes | None, expected_ascii: bytes | None) -> bool:
    """Compare la clé en temps constant sur des octets ASCII uniquement."""
    if not candidate or expected_ascii is None:
        return False
    # Rejette tout octet non-ASCII avant comparaison.
    if any(b > 127 for b in candidate):
        return False
    return secrets.compare_digest(candidate, expected_ascii)


def is_valid_api_key_str(candidate: str | None, expected_ascii: bytes | None) -> bool:
    if not candidate or expected_ascii is None:
        return False
    try:
        raw = candidate.encode("ascii")
    except UnicodeEncodeError:
        return False
    return secrets.compare_digest(raw, expected_ascii)


def extract_bearer_token(headers: list[tuple[bytes, bytes]]) -> str | None:
    """Extrait le jeton Bearer depuis l'en-tête Authorization."""
    raw = extract_header_bytes(headers, b"authorization")
    if not raw:
        return None
    try:
        header_str = raw.decode("ascii")
    except UnicodeDecodeError:
        return None
    return parse_bearer_value(header_str)


def has_secret_query_param(query_string: bytes) -> bool:
    """Détecte si un secret est passé dans les paramètres d'URL."""
    if not query_string:
        return False
    try:
        params = parse_qs(query_string.decode("ascii"), keep_blank_values=True)
    except UnicodeDecodeError:
        return False
    return any(name in params for name in ("token", "api_key", "key"))


def _scope_for_http_path(path: str) -> str | None:
    if path == "/ocr":
        return "ocr"
    if path == "/stt":
        return "stt"
    return None


async def _send_json(
    send: Callable[[dict[str, Any]], Awaitable[None]],
    status: int,
    payload: dict[str, Any],
    extra_headers: list[tuple[bytes, bytes]] | None = None,
) -> None:
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    headers: list[tuple[bytes, bytes]] = [
        (b"content-type", b"application/json; charset=utf-8"),
        (b"content-length", str(len(body)).encode("ascii")),
    ]
    if extra_headers:
        headers.extend(extra_headers)
    await send({"type": "http.response.start", "status": status, "headers": headers})
    await send({"type": "http.response.body", "body": body, "more_body": False})


class ApiGuardMiddleware:
    """Protège l'application avant que FastAPI ne lise le corps de la requête."""

    def __init__(
        self,
        app: ASGIApp,
        *,
        api_key_bytes: bytes | None = None,
        token_verifier: MediaTokenVerifier | None = None,
        max_upload_bytes: int,
        max_pending: int,
        retry_after_seconds: int = 5,
        cors_allow_origins: tuple[str, ...] = ("*",),
    ) -> None:
        if api_key_bytes is None and token_verifier is None:
            raise ValueError("Au moins api_key_bytes ou token_verifier est requis.")
        self.app = app
        self.api_key_bytes = api_key_bytes
        self.token_verifier = token_verifier
        self.max_upload_bytes = max_upload_bytes
        self.max_pending = max_pending
        self.retry_after_seconds = retry_after_seconds
        self.cors_allow_origins = cors_allow_origins
        self._in_flight = 0
        self._lock = asyncio.Lock()

    def _cors_headers(self, origin: bytes | None) -> list[tuple[bytes, bytes]]:
        if not self.cors_allow_origins:
            return []
        if "*" in self.cors_allow_origins:
            return [(b"access-control-allow-origin", b"*")]
        if origin is None:
            return []
        try:
            origin_str = origin.decode("ascii")
        except UnicodeDecodeError:
            return []
        if origin_str in self.cors_allow_origins:
            return [
                (b"access-control-allow-origin", origin),
                (b"vary", b"Origin"),
            ]
        return []

    async def __call__(
        self,
        scope: dict[str, Any],
        receive: Callable[[], Awaitable[dict[str, Any]]],
        send: Callable[[dict[str, Any]], Awaitable[None]],
    ) -> None:
        scope_type = scope.get("type")

        if scope_type == "websocket":
            # Ne consomme pas le jeton Bearer ici pour éviter une double consommation
            # du jti anti-rejeu : la route WebSocket gère l'authentification complète.
            headers = scope.get("headers", [])
            provided = extract_header_bytes(headers, b"x-api-key")
            if provided is not None and not is_valid_api_key_bytes(provided, self.api_key_bytes):
                await send({"type": "websocket.close", "code": 4401, "reason": "Clé API invalide."})
                return
            await self.app(scope, receive, send)
            return

        if scope_type != "http":
            await self.app(scope, receive, send)
            return

        path = scope.get("path", "")
        method = scope.get("method", "").upper()
        headers = scope.get("headers", [])
        cors_headers = self._cors_headers(extract_header_bytes(headers, b"origin"))

        if method == "OPTIONS":
            preflight_headers: list[tuple[bytes, bytes]] = [
                *cors_headers,
                (b"access-control-allow-methods", b"GET, POST, OPTIONS"),
                (b"access-control-allow-headers", b"Content-Type, Authorization, X-API-Key"),
                (b"access-control-max-age", b"600"),
                (b"content-length", b"0"),
            ]
            await send({"type": "http.response.start", "status": 204, "headers": preflight_headers})
            await send({"type": "http.response.body", "body": b"", "more_body": False})
            return

        async def send_with_cors(message: dict[str, Any]) -> None:
            if cors_headers and message.get("type") == "http.response.start":
                existing = list(message.get("headers", []))
                existing_names = {k.lower() for k, _ in existing}
                merged = existing + [
                    (k, v) for k, v in cors_headers if k.lower() not in existing_names
                ]
                message = {**message, "headers": merged}
            await send(message)

        # /health reste accessible sans clé pour la supervision.
        if path == "/health" and method == "GET":
            await self.app(scope, receive, send_with_cors)
            return

        if has_secret_query_param(scope.get("query_string", b"")):
            await _send_json(
                send_with_cors,
                401,
                {"detail": "Aucun jeton ni clé ne doit passer dans l'URL."},
            )
            return

        provided_key = extract_header_bytes(headers, b"x-api-key")
        key_ok = is_valid_api_key_bytes(provided_key, self.api_key_bytes)

        expected_scope = _scope_for_http_path(path)
        token_ok = False
        if not key_ok and self.token_verifier is not None and expected_scope is not None:
            bearer = extract_bearer_token(headers)
            token_ok, _ = self.token_verifier.verify(bearer, expected_scope=expected_scope)

        if not key_ok and not token_ok:
            await _send_json(send_with_cors, 401, {"detail": "Authentification absente ou invalide."})
            return

        # Rejet immédiat si Content-Length annonce déjà un dépassement.
        content_length_raw = extract_header_bytes(headers, b"content-length")
        if content_length_raw is not None:
            try:
                announced = int(content_length_raw.decode("ascii").strip())
                if announced > self.max_upload_bytes:
                    await _send_json(send_with_cors, 413, {"detail": "Fichier trop volumineux."})
                    return
            except ValueError:
                pass

        async with self._lock:
            if self._in_flight >= self.max_pending:
                await _send_json(
                    send_with_cors,
                    503,
                    {"detail": "Trop de requêtes en attente, réessaie dans un instant."},
                    extra_headers=[(b"retry-after", str(self.retry_after_seconds).encode("ascii"))],
                )
                return
            self._in_flight += 1

        received_bytes = 0
        response_started = False
        limit_exceeded = False

        async def limited_receive() -> dict[str, Any]:
            nonlocal received_bytes, limit_exceeded
            message = await receive()
            if message.get("type") == "http.request":
                chunk = message.get("body", b"")
                received_bytes += len(chunk)
                if received_bytes > self.max_upload_bytes:
                    limit_exceeded = True
                    raise _PayloadTooLargeError()
            return message

        async def guarded_send(message: dict[str, Any]) -> None:
            nonlocal response_started
            if limit_exceeded:
                return
            if message.get("type") == "http.response.start":
                response_started = True
            await send_with_cors(message)

        try:
            await self.app(scope, limited_receive, guarded_send)
        except _PayloadTooLargeError:
            if not response_started:
                await _send_json(send_with_cors, 413, {"detail": "Fichier trop volumineux."})
        finally:
            async with self._lock:
                self._in_flight -= 1
