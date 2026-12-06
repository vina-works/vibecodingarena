"""Tests de la garde ASGI : 401, 413 (normal et chunked), 503 et /health."""

from __future__ import annotations

import asyncio
from typing import Any

import httpx
import pytest
from fastapi import FastAPI, Request

from common.config import validate_api_key_setting
from gateway.guard import ApiGuardMiddleware

VALID_KEY = "a" * 40


def _make_guarded_app(*, max_upload_bytes: int = 1024, max_pending: int = 2, delay: float = 0.0) -> ApiGuardMiddleware:
    app = FastAPI()

    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    @app.post("/echo")
    async def echo(request: Request) -> dict[str, int]:
        if delay > 0:
            await asyncio.sleep(delay)
        body = await request.body()
        return {"size": len(body)}

    return ApiGuardMiddleware(
        app,
        api_key_bytes=VALID_KEY.encode("ascii"),
        max_upload_bytes=max_upload_bytes,
        max_pending=max_pending,
    )


def test_validate_api_key_rejects_short_or_non_ascii() -> None:
    with pytest.raises(ValueError):
        validate_api_key_setting("trop-court")
    with pytest.raises(ValueError):
        validate_api_key_setting("é" * 40)
    assert validate_api_key_setting(VALID_KEY) == VALID_KEY.encode("ascii")


@pytest.mark.asyncio
async def test_health_is_public_without_key() -> None:
    guarded = _make_guarded_app()
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        resp = await client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


@pytest.mark.asyncio
async def test_auth_rejects_missing_wrong_and_non_ascii_key() -> None:
    guarded = _make_guarded_app()
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        r_missing = await client.post("/echo", content=b"ok")
        r_wrong = await client.post("/echo", content=b"ok", headers={"X-API-Key": "b" * 40})

    assert r_missing.status_code == 401
    assert r_wrong.status_code == 401

    # Vérifie un en-tête brut contenant des octets non-ASCII au niveau ASGI.
    sent: list[dict[str, Any]] = []
    scope = {
        "type": "http",
        "method": "POST",
        "path": "/echo",
        "headers": [(b"x-api-key", "clé-invalide".encode("utf-8"))],
    }

    async def receive() -> dict[str, Any]:
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(msg: dict[str, Any]) -> None:
        sent.append(msg)

    await guarded(scope, receive, send)
    assert sent[0]["status"] == 401


@pytest.mark.asyncio
async def test_payload_too_large_normal_and_chunked() -> None:
    guarded = _make_guarded_app(max_upload_bytes=100)
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        # Envoi normal avec Content-Length > 100
        r_normal = await client.post("/echo", content=b"x" * 150, headers={"X-API-Key": VALID_KEY})
        assert r_normal.status_code == 413

        # Envoi par morceaux (chunked, sans Content-Length) > 100
        async def chunk_stream():
            for _ in range(5):
                yield b"y" * 30

        r_chunked = await client.post("/echo", content=chunk_stream(), headers={"X-API-Key": VALID_KEY})
        assert r_chunked.status_code == 413

        # Envoi dans la limite
        r_ok = await client.post("/echo", content=b"z" * 50, headers={"X-API-Key": VALID_KEY})
        assert r_ok.status_code == 200
        assert r_ok.json() == {"size": 50}


@pytest.mark.asyncio
async def test_max_pending_returns_503_with_retry_after() -> None:
    guarded = _make_guarded_app(max_pending=1, delay=0.15)
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        t1 = asyncio.create_task(client.post("/echo", content=b"1", headers={"X-API-Key": VALID_KEY}))
        await asyncio.sleep(0.03)
        r2 = await client.post("/echo", content=b"2", headers={"X-API-Key": VALID_KEY})
        r1 = await t1

    assert r1.status_code == 200
    assert r2.status_code == 503
    assert r2.headers.get("retry-after") == "5"


@pytest.mark.asyncio
async def test_cors_preflight_allows_options_without_api_key() -> None:
    guarded = _make_guarded_app()
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        resp = await client.options(
            "/ocr",
            headers={
                "Origin": "http://localhost:8080",
                "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "X-API-Key, Content-Type",
            },
        )
    assert resp.status_code == 204
    assert resp.headers.get("access-control-allow-origin") == "*"
    assert "POST" in (resp.headers.get("access-control-allow-methods") or "")
    allow_headers = resp.headers.get("access-control-allow-headers") or ""
    assert "Authorization" in allow_headers
    assert "X-API-Key" in allow_headers


@pytest.mark.asyncio
async def test_cors_headers_on_200_and_401_and_restricted_origins() -> None:
    app = FastAPI()

    @app.post("/echo")
    async def echo() -> dict[str, str]:
        return {"ok": "yes"}

    guarded = ApiGuardMiddleware(
        app,
        api_key_bytes=VALID_KEY.encode("ascii"),
        max_upload_bytes=1024,
        max_pending=2,
        cors_allow_origins=("https://app.example.fr",),
    )
    transport = httpx.ASGITransport(app=guarded)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        r_ok = await client.post(
            "/echo",
            headers={"Origin": "https://app.example.fr", "X-API-Key": VALID_KEY},
        )
        r_unauth = await client.post(
            "/echo",
            headers={"Origin": "https://app.example.fr"},
        )
        r_other = await client.post(
            "/echo",
            headers={"Origin": "https://evil.example", "X-API-Key": VALID_KEY},
        )

    assert r_ok.status_code == 200
    assert r_ok.headers.get("access-control-allow-origin") == "https://app.example.fr"
    assert r_ok.headers.get("vary") == "Origin"
    assert r_unauth.status_code == 401
    assert r_unauth.headers.get("access-control-allow-origin") == "https://app.example.fr"
    assert "access-control-allow-origin" not in r_other.headers

