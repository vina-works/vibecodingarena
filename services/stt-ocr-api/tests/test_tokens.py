"""Tests des jetons court terme (HS256, scopes, anti-rejeu) sur HTTP et WebSocket."""

from __future__ import annotations

import base64
import json
from contextlib import asynccontextmanager

import httpx
import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from common.config import GatewaySettings
from gateway.main import create_gateway_app
from gateway.tokens import MediaTokenVerifier, create_media_token, validate_secret_setting

SECRET = "s" * 40
SECRET_BYTES = SECRET.encode("ascii")


def test_validate_secret_setting_rejects_short_or_non_ascii() -> None:
    with pytest.raises(ValueError):
        validate_secret_setting("trop-court")
    with pytest.raises(ValueError):
        validate_secret_setting("é" * 40)
    assert validate_secret_setting(SECRET) == SECRET_BYTES


def test_gateway_settings_accepts_media_secret_only_and_rejects_empty(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("API_KEY", raising=False)
    monkeypatch.delenv("MEDIA_TOKEN_SECRET", raising=False)
    with pytest.raises(ValueError):
        GatewaySettings.from_env()

    monkeypatch.setenv("MEDIA_TOKEN_SECRET", SECRET)
    cfg = GatewaySettings.from_env()
    assert cfg.api_key_bytes is None
    assert cfg.media_token_secret_bytes == SECRET_BYTES


def test_verifier_validates_claims_signature_expiry_ttl_and_replay() -> None:
    now = [1_700_000_000.0]
    verifier = MediaTokenVerifier(SECRET_BYTES, max_ttl_seconds=120, now_fn=lambda: now[0])

    token = create_media_token(
        SECRET_BYTES,
        sub="user-1",
        scope="ocr",
        ttl_seconds=90,
        iat=1_700_000_000,
        jti="jti-1",
    )
    ok, sub = verifier.verify(token, expected_scope="ocr")
    assert ok is True
    assert sub == "user-1"

    # Rejeu du même jti refusé.
    assert verifier.verify(token, expected_scope="ocr") == (False, "")

    # Mauvais scope refusé.
    t_stt = create_media_token(SECRET_BYTES, sub="user-1", scope="stt", iat=1_700_000_000, jti="jti-2")
    assert verifier.verify(t_stt, expected_scope="ocr") == (False, "")

    # Signature altérée refusée.
    h, p, s = token.split(".")
    tampered = f"{h}.{p}.{'A' * len(s)}"
    assert verifier.verify(tampered, expected_scope="ocr") == (False, "")

    # alg=none refusé.
    none_header = base64.urlsafe_b64encode(b'{"alg":"none","typ":"JWT"}').rstrip(b"=").decode("ascii")
    assert verifier.verify(f"{none_header}.{p}.{s}", expected_scope="ocr") == (False, "")

    # Audience invalide refusée.
    bad_aud = create_media_token(
        SECRET_BYTES,
        sub="user-1",
        scope="ocr",
        iat=1_700_000_000,
        jti="jti-3",
        aud="autre-api",
    )
    assert verifier.verify(bad_aud, expected_scope="ocr") == (False, "")

    # TTL > max_ttl_seconds refusé.
    too_long = create_media_token(
        SECRET_BYTES,
        sub="user-1",
        scope="ocr",
        ttl_seconds=300,
        iat=1_700_000_000,
        jti="jti-4",
    )
    assert verifier.verify(too_long, expected_scope="ocr") == (False, "")

    # Jeton expiré refusé.
    expiring = create_media_token(
        SECRET_BYTES,
        sub="user-1",
        scope="ocr",
        ttl_seconds=30,
        iat=1_700_000_000,
        jti="jti-5",
    )
    now[0] = 1_700_000_030.0
    assert verifier.verify(expiring, expected_scope="ocr") == (False, "")


@pytest.mark.asyncio
async def test_http_ocr_accepts_bearer_token_once_and_rejects_wrong_scope_or_query() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"text": "Atelier chant"})

    async_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    cfg = GatewaySettings(api_key_bytes=None, media_token_secret_bytes=SECRET_BYTES)
    _, guarded = create_gateway_app(cfg, http_client=async_client)

    token_ocr = create_media_token(SECRET_BYTES, sub="user-1", scope="ocr", jti="http-ocr-1")
    token_stt = create_media_token(SECRET_BYTES, sub="user-1", scope="stt", jti="http-stt-1")

    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        r_ok = await client.post(
            "/ocr",
            content=b"img",
            headers={"Authorization": f"Bearer {token_ocr}"},
        )
        assert r_ok.status_code == 200
        assert r_ok.json() == {"text": "Atelier chant"}

        # Rejeu du même jeton OCR refusé.
        r_replay = await client.post(
            "/ocr",
            content=b"img",
            headers={"Authorization": f"Bearer {token_ocr}"},
        )
        assert r_replay.status_code == 401

        # Scope stt refusé sur /ocr.
        r_wrong_scope = await client.post(
            "/ocr",
            content=b"img",
            headers={"Authorization": f"Bearer {token_stt}"},
        )
        assert r_wrong_scope.status_code == 401

        # Secret en query param refusé.
        r_query = await client.post(f"/ocr?token={token_ocr}", content=b"img")
        assert r_query.status_code == 401

    await async_client.aclose()


def test_ws_stt_stream_accepts_token_once_and_rejects_replay_wrong_scope_or_query(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    class _FakeUpstreamWs:
        async def send(self, data: object) -> None:
            pass

        async def close(self) -> None:
            pass

        def __aiter__(self):
            return self

        async def __anext__(self) -> str:
            raise StopAsyncIteration

    @asynccontextmanager
    async def _fake_connect(*args, **kwargs):
        yield _FakeUpstreamWs()

    monkeypatch.setattr("gateway.main.websockets.connect", _fake_connect)

    cfg = GatewaySettings(api_key_bytes=None, media_token_secret_bytes=SECRET_BYTES)
    _, guarded = create_gateway_app(cfg)
    client = TestClient(guarded)

    token_stt = create_media_token(SECRET_BYTES, sub="user-1", scope="stt", jti="ws-stt-1")
    token_ocr = create_media_token(SECRET_BYTES, sub="user-1", scope="ocr", jti="ws-ocr-1")

    # 1. Token STT valide par premier message auth -> auth_ok
    with client.websocket_connect("/stt/stream") as ws:
        ws.send_text(json.dumps({"type": "auth", "token": token_stt}))
        reply = json.loads(ws.receive_text())
        assert reply == {"type": "auth_ok"}

    # 2. Rejeu du même jeton refusé (fermeture 4401)
    with client.websocket_connect("/stt/stream") as ws:
        ws.send_text(json.dumps({"type": "auth", "token": token_stt}))
        msg = ws.receive()
        assert msg["type"] == "websocket.close"
        assert msg["code"] == 4401

    # 3. Mauvais scope (ocr) refusé
    with client.websocket_connect("/stt/stream") as ws:
        ws.send_text(json.dumps({"type": "auth", "token": token_ocr}))
        msg = ws.receive()
        assert msg["type"] == "websocket.close"
        assert msg["code"] == 4401

    # 4. Jeton dans l'URL refusé avant acceptation
    with pytest.raises(WebSocketDisconnect) as exc_info:
        with client.websocket_connect(f"/stt/stream?token={token_ocr}"):
            pass
    assert exc_info.value.code == 4401
