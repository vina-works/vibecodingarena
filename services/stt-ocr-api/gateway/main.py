"""Point d'entrée HTTP et WebSocket de la passerelle Tailscale (:8010)."""

from __future__ import annotations

import asyncio
import json
import logging
from typing import Any
from urllib.parse import urlparse, urlunparse

import httpx
import websockets
from fastapi import FastAPI, Request, Response, WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse
from websockets.exceptions import ConnectionClosed

from common.config import GatewaySettings
from gateway.guard import ApiGuardMiddleware, is_valid_api_key_str
from gateway.tokens import MediaTokenVerifier, parse_bearer_value

logger = logging.getLogger("stt_ocr.gateway")


_LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}


def _http_to_ws_url(url: str) -> str:
    parsed = urlparse(url)
    scheme = parsed.scheme.lower()
    if scheme in {"https", "wss"}:
        return urlunparse(parsed._replace(scheme="wss"))
    if scheme in {"http", "ws"}:
        target_scheme = "ws" if (parsed.hostname or "").lower() in _LOOPBACK_HOSTS else "wss"
        return urlunparse(parsed._replace(scheme=target_scheme))
    return url


def _has_secret_ws_query_param(websocket: WebSocket) -> bool:
    return any(param in websocket.query_params for param in ("api_key", "key", "token"))


async def _probe_upstream_health(client: httpx.AsyncClient, url: str) -> dict[str, Any]:
    try:
        resp = await client.get(f"{url}/health", timeout=3.0)
        if resp.status_code == 200:
            return resp.json()
        return {"status": "error", "http_status": resp.status_code}
    except Exception:
        return {"status": "unreachable", "loaded": False}


async def _build_health_response(client: httpx.AsyncClient, cfg: GatewaySettings) -> JSONResponse:
    stt_status, ocr_status = await asyncio.gather(
        _probe_upstream_health(client, cfg.stt_upstream_url),
        _probe_upstream_health(client, cfg.ocr_upstream_url),
    )
    all_ok = stt_status.get("status") == "ok" and ocr_status.get("status") == "ok"
    return JSONResponse(
        status_code=200 if all_ok else 503,
        content={
            "status": "ok" if all_ok else "degraded",
            "stt": stt_status,
            "ocr": ocr_status,
        },
    )


async def _forward_post_request(
    client: httpx.AsyncClient,
    request: Request,
    target_url: str,
) -> Response:
    body = await request.body()
    forward_headers: dict[str, str] = {}
    content_type = request.headers.get("content-type")
    if content_type:
        forward_headers["content-type"] = content_type

    try:
        upstream = await client.post(
            target_url,
            content=body,
            headers=forward_headers,
            params=request.query_params,
        )
    except httpx.TimeoutException:
        return JSONResponse(status_code=504, content={"detail": "Le service interne a dépassé le délai."})
    except httpx.HTTPError:
        return JSONResponse(status_code=502, content={"detail": "Service interne indisponible."})

    resp_headers: dict[str, str] = {}
    retry_after = upstream.headers.get("retry-after")
    if retry_after:
        resp_headers["Retry-After"] = retry_after
    return Response(
        content=upstream.content,
        status_code=upstream.status_code,
        media_type=upstream.headers.get("content-type", "application/json"),
        headers=resp_headers,
    )


def _verify_ws_auth_payload(
    payload: dict[str, Any],
    cfg: GatewaySettings,
    token_verifier: MediaTokenVerifier | None,
) -> bool:
    if is_valid_api_key_str(payload.get("api_key"), cfg.api_key_bytes):
        return True
    if token_verifier is None:
        return False
    raw_token = payload.get("token")
    if not isinstance(raw_token, str):
        return False
    token_ok, _ = token_verifier.verify(raw_token, expected_scope="stt")
    return token_ok


async def _authenticate_ws_stream(
    websocket: WebSocket,
    cfg: GatewaySettings,
    token_verifier: MediaTokenVerifier | None,
) -> bool:
    header_key = websocket.headers.get("x-api-key")
    if is_valid_api_key_str(header_key, cfg.api_key_bytes):
        return True

    header_bearer = parse_bearer_value(websocket.headers.get("authorization"))
    if token_verifier is not None and header_bearer is not None:
        token_ok, _ = token_verifier.verify(header_bearer, expected_scope="stt")
        if token_ok:
            return True

    try:
        raw_msg = await asyncio.wait_for(
            websocket.receive_text(),
            timeout=cfg.ws_auth_timeout_seconds,
        )
        payload = json.loads(raw_msg)
    except (asyncio.TimeoutError, WebSocketDisconnect, json.JSONDecodeError):
        await websocket.close(code=4401, reason="Authentification requise.")
        return False

    if not isinstance(payload, dict) or payload.get("type") != "auth":
        await websocket.close(code=4401, reason="Premier message auth attendu.")
        return False

    if not _verify_ws_auth_payload(payload, cfg, token_verifier):
        await websocket.close(code=4401, reason="Authentification invalide.")
        return False

    await websocket.send_text(json.dumps({"type": "auth_ok"}))
    return True


async def _relay_client_to_upstream(websocket: WebSocket, upstream_ws: Any) -> None:
    while True:
        msg = await websocket.receive()
        if msg.get("type") == "websocket.disconnect":
            await upstream_ws.close()
            break
        if msg.get("bytes") is not None:
            await upstream_ws.send(msg["bytes"])
        elif msg.get("text") is not None:
            await upstream_ws.send(msg["text"])


async def _relay_upstream_to_client(websocket: WebSocket, upstream_ws: Any) -> None:
    async for frame in upstream_ws:
        if isinstance(frame, bytes):
            await websocket.send_bytes(frame)
        else:
            await websocket.send_text(frame)


async def _send_ws_upstream_error(websocket: WebSocket) -> None:
    try:
        await websocket.send_text(
            json.dumps(
                {
                    "type": "error",
                    "code": "upstream_unavailable",
                    "message": "Service STT indisponible.",
                },
                ensure_ascii=False,
            )
        )
    except Exception:
        pass


async def _close_ws_quietly(websocket: WebSocket) -> None:
    try:
        await websocket.close()
    except Exception:
        pass


async def _relay_ws_stream(websocket: WebSocket, ws_upstream_url: str) -> None:
    try:
        async with websockets.connect(
            ws_upstream_url,
            max_size=4 * 1024 * 1024,
            open_timeout=5.0,
        ) as upstream_ws:
            tasks = [
                asyncio.create_task(_relay_client_to_upstream(websocket, upstream_ws)),
                asyncio.create_task(_relay_upstream_to_client(websocket, upstream_ws)),
            ]
            done, pending = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
            for task in pending:
                task.cancel()
            for task in done:
                exc = task.exception()
                if exc and not isinstance(exc, (WebSocketDisconnect, ConnectionClosed)):
                    logger.warning("Erreur relais WebSocket STT: %s", type(exc).__name__)
    except Exception as exc:
        logger.warning("Connexion WebSocket interne impossible: %s", type(exc).__name__)
        await _send_ws_upstream_error(websocket)
    finally:
        await _close_ws_quietly(websocket)


def create_gateway_app(
    settings: GatewaySettings | None = None,
    *,
    http_client: httpx.AsyncClient | None = None,
) -> tuple[FastAPI, ApiGuardMiddleware]:
    """Construit l'application FastAPI enveloppée par la garde ASGI."""
    cfg = settings or GatewaySettings.from_env()
    token_verifier = (
        MediaTokenVerifier(cfg.media_token_secret_bytes)
        if cfg.media_token_secret_bytes is not None
        else None
    )
    fastapi_app = FastAPI(title="Passerelle API STT et OCR", docs_url=None, redoc_url=None)

    owns_client = http_client is None
    client = http_client or httpx.AsyncClient(timeout=cfg.upstream_timeout_seconds)

    @fastapi_app.on_event("shutdown")
    async def _shutdown() -> None:
        if owns_client:
            await client.aclose()

    @fastapi_app.get("/health")
    async def health() -> JSONResponse:
        return await _build_health_response(client, cfg)

    @fastapi_app.post("/stt")
    async def stt_batch(request: Request) -> Response:
        return await _forward_post_request(client, request, f"{cfg.stt_upstream_url}/stt")

    @fastapi_app.post("/ocr")
    async def ocr_route(request: Request) -> Response:
        return await _forward_post_request(client, request, f"{cfg.ocr_upstream_url}/ocr")

    @fastapi_app.websocket("/stt/stream")
    async def stt_stream(websocket: WebSocket) -> None:
        # Refus explicite si un secret est passé dans l'URL (risque de fuite dans les logs).
        if _has_secret_ws_query_param(websocket):
            await websocket.close(code=4401, reason="Aucun jeton ni clé ne doit passer dans l'URL.")
            return

        await websocket.accept()
        if not await _authenticate_ws_stream(websocket, cfg, token_verifier):
            return

        ws_upstream_url = f"{_http_to_ws_url(cfg.stt_upstream_url)}/stt/stream"
        await _relay_ws_stream(websocket, ws_upstream_url)

    guarded = ApiGuardMiddleware(
        fastapi_app,
        api_key_bytes=cfg.api_key_bytes,
        token_verifier=token_verifier,
        max_upload_bytes=cfg.max_upload_bytes,
        max_pending=cfg.max_pending,
        cors_allow_origins=cfg.cors_allow_origins,
    )
    return fastapi_app, guarded


def _build_default_app() -> ApiGuardMiddleware:
    _, guarded = create_gateway_app()
    return guarded


# Chargement paresseux uniquement lorsqu'Uvicorn importe `gateway.main:app`.
if __name__ != "__main__":
    import os

    if os.environ.get("API_KEY") or os.environ.get("MEDIA_TOKEN_SECRET"):
        app = _build_default_app()
