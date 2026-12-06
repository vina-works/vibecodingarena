"""Validation et création des jetons court terme HMAC-SHA256 pour la passerelle."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import threading
import time
import uuid
from typing import Any, Callable

MEDIA_TOKEN_AUDIENCE = "stt-ocr-api"
ALLOWED_SCOPES = frozenset({"ocr", "stt"})
MIN_SECRET_LENGTH = 32


def validate_secret_setting(secret: str, env_name: str = "MEDIA_TOKEN_SECRET") -> bytes:
    """Valide un secret au démarrage et retourne sa forme en octets ASCII."""
    if len(secret) < MIN_SECRET_LENGTH:
        raise ValueError(f"{env_name} doit contenir au moins {MIN_SECRET_LENGTH} caractères.")
    try:
        return secret.encode("ascii")
    except UnicodeEncodeError as exc:
        raise ValueError(f"{env_name} doit contenir uniquement des caractères ASCII.") from exc


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(segment: str) -> bytes:
    padding = "=" * ((4 - len(segment) % 4) % 4)
    return base64.urlsafe_b64decode(segment + padding)


def create_media_token(
    secret_bytes: bytes,
    *,
    sub: str,
    scope: str,
    ttl_seconds: int = 90,
    jti: str | None = None,
    iat: int | None = None,
    aud: str = MEDIA_TOKEN_AUDIENCE,
) -> str:
    """Crée un jeton JWT HS256 court terme (utile pour les tests et outils serveur)."""
    issued_at = int(time.time()) if iat is None else iat
    header = _b64url_encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode("utf-8"))
    payload = _b64url_encode(
        json.dumps(
            {
                "sub": sub,
                "scope": scope,
                "aud": aud,
                "iat": issued_at,
                "exp": issued_at + ttl_seconds,
                "jti": jti or str(uuid.uuid4()),
            },
            separators=(",", ":"),
        ).encode("utf-8")
    )
    signing_input = f"{header}.{payload}".encode("ascii")
    signature = hmac.new(secret_bytes, signing_input, hashlib.sha256).digest()
    return f"{header}.{payload}.{_b64url_encode(signature)}"


class MediaTokenVerifier:
    """Vérifie la signature HS256, les bornes temporelles, le scope et l'usage unique (jti)."""

    def __init__(
        self,
        secret_bytes: bytes,
        *,
        max_ttl_seconds: int = 120,
        clock_skew_seconds: int = 10,
        max_jti_cache: int = 10_000,
        now_fn: Callable[[], float] = time.time,
    ) -> None:
        self._secret_bytes = secret_bytes
        self._max_ttl_seconds = max_ttl_seconds
        self._clock_skew_seconds = clock_skew_seconds
        self._max_jti_cache = max_jti_cache
        self._now_fn = now_fn
        self._seen_jti: dict[str, int] = {}
        self._lock = threading.Lock()

    def verify(self, token: str | None, *, expected_scope: str) -> tuple[bool, str]:
        if not token or not isinstance(token, str) or expected_scope not in ALLOWED_SCOPES:
            return False, ""
        try:
            token.encode("ascii")
        except UnicodeEncodeError:
            return False, ""

        parts = token.split(".")
        if len(parts) != 3 or any(not p for p in parts):
            return False, ""
        raw_header, raw_payload, raw_sig = parts

        try:
            header = json.loads(_b64url_decode(raw_header).decode("utf-8"))
            payload = json.loads(_b64url_decode(raw_payload).decode("utf-8"))
            sig_bytes = _b64url_decode(raw_sig)
        except Exception:
            return False, ""

        if not isinstance(header, dict) or header.get("alg") != "HS256" or header.get("typ") != "JWT":
            return False, ""
        if not isinstance(payload, dict):
            return False, ""

        signing_input = f"{raw_header}.{raw_payload}".encode("ascii")
        expected_sig = hmac.new(self._secret_bytes, signing_input, hashlib.sha256).digest()
        if not hmac.compare_digest(sig_bytes, expected_sig):
            return False, ""

        sub = payload.get("sub")
        scope = payload.get("scope")
        aud = payload.get("aud")
        jti = payload.get("jti")
        iat = payload.get("iat")
        exp = payload.get("exp")

        if (
            not isinstance(sub, str)
            or not sub.strip()
            or scope != expected_scope
            or aud != MEDIA_TOKEN_AUDIENCE
            or not isinstance(jti, str)
            or not jti.strip()
            or isinstance(iat, bool)
            or isinstance(exp, bool)
            or not isinstance(iat, int)
            or not isinstance(exp, int)
        ):
            return False, ""

        now = self._now_fn()
        if now >= exp:
            return False, ""
        if iat > now + self._clock_skew_seconds:
            return False, ""
        ttl = exp - iat
        if ttl <= 0 or ttl > self._max_ttl_seconds:
            return False, ""

        with self._lock:
            expired_keys = [key for key, exp_ts in self._seen_jti.items() if exp_ts <= now]
            for key in expired_keys:
                del self._seen_jti[key]
            if jti in self._seen_jti:
                return False, ""
            if len(self._seen_jti) >= self._max_jti_cache:
                return False, ""
            self._seen_jti[jti] = exp

        return True, sub


def parse_bearer_value(raw_header: str | None) -> str | None:
    """Extrait le jeton d'un en-tête Authorization: Bearer <token>."""
    if not raw_header:
        return None
    parts = raw_header.strip().split(None, 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    token = parts[1].strip()
    return token or None
