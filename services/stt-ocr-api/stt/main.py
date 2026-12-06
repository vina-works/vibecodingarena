"""Application FastAPI interne du service STT (:8011) avec HTTP batch et WebSocket streaming."""

from __future__ import annotations

import asyncio
import json
import logging
from contextlib import asynccontextmanager
from typing import Any

from fastapi import FastAPI, File, Form, UploadFile, WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse

from common.audio import (
    TARGET_SAMPLE_RATE,
    AudioValidationError,
    decode_wav_to_mono_16k,
    pcm_s16le_bytes_to_float32,
    validate_language,
)
from common.config import SttSettings
from stt.engine import NemoSttEngine, SttEngineProtocol

logger = logging.getLogger("stt_ocr.stt.api")


async def _send_ws_json(websocket: WebSocket, payload: dict[str, Any]) -> None:
    await websocket.send_text(json.dumps(payload, ensure_ascii=False))


async def _send_ws_error(websocket: WebSocket, code: str, message: str) -> None:
    await _send_ws_json(websocket, {"type": "error", "code": code, "message": message})


async def _reject_busy_stream(websocket: WebSocket) -> None:
    await websocket.accept()
    await _send_ws_error(
        websocket,
        "busy",
        "Trop de flux vocaux simultanés, réessaie dans un instant.",
    )
    await websocket.close(code=1013, reason="Service occupé.")


def _parse_start_language(payload: dict[str, Any]) -> str:
    try:
        language = validate_language(payload.get("language", "auto"))
        sample_rate = int(payload.get("sample_rate", TARGET_SAMPLE_RATE))
        encoding = str(payload.get("encoding", "pcm_s16le"))
    except ValueError as exc:
        raise AudioValidationError(422, "Paramètres start invalides.") from exc
    if sample_rate != TARGET_SAMPLE_RATE or encoding != "pcm_s16le":
        raise AudioValidationError(422, "Format attendu : pcm_s16le mono 16000 Hz.")
    return language


async def _transcribe_batch(
    stt_engine: SttEngineProtocol,
    cfg: SttSettings,
    file: UploadFile,
    language: str,
) -> JSONResponse:
    try:
        lang = validate_language(language)
        raw = await file.read()
        audio_16k = decode_wav_to_mono_16k(raw, max_seconds=cfg.max_audio_seconds)
        text = await asyncio.to_thread(stt_engine.transcribe_wav, audio_16k, lang)
    except AudioValidationError as exc:
        return JSONResponse(status_code=exc.status_code, content={"detail": exc.message})
    return JSONResponse(status_code=200, content={"text": text})


class _SttStreamRunner:
    """Pilote le cycle de vie d'une connexion WebSocket de streaming STT."""

    def __init__(
        self,
        websocket: WebSocket,
        stt_engine: SttEngineProtocol,
        cfg: SttSettings,
    ) -> None:
        self._websocket = websocket
        self._stt_engine = stt_engine
        self._cfg = cfg
        self._language = "auto"
        self._total_samples = 0
        self._max_samples = cfg.max_audio_seconds * TARGET_SAMPLE_RATE
        self._seq = 0
        self._session: Any = None

    async def _handle_start(self, payload: dict[str, Any]) -> bool:
        try:
            self._language = _parse_start_language(payload)
            self._session = await asyncio.to_thread(
                self._stt_engine.create_stream_session,
                self._language,
            )
        except AudioValidationError as exc:
            await _send_ws_error(self._websocket, "invalid_config", exc.message)
            await self._websocket.close(code=1008)
            return False

        await _send_ws_json(self._websocket, {"type": "ready", "language": self._language})
        return True

    async def _handle_end(self) -> None:
        final_text = ""
        if self._session is not None:
            final_text = await asyncio.to_thread(self._session.finish)
        await _send_ws_json(self._websocket, {"type": "final", "text": final_text})

    async def _handle_text_message(self, raw_text: str) -> bool:
        try:
            payload = json.loads(raw_text)
        except json.JSONDecodeError:
            await _send_ws_error(self._websocket, "invalid_json", "Message de contrôle JSON invalide.")
            return True

        msg_type = payload.get("type")
        if msg_type == "start":
            return await self._handle_start(payload)
        if msg_type == "end":
            await self._handle_end()
            return False
        return True

    async def _handle_bytes_message(self, raw_bytes: bytes) -> bool:
        if self._session is None:
            self._session = await asyncio.to_thread(
                self._stt_engine.create_stream_session,
                self._language,
            )

        try:
            samples = pcm_s16le_bytes_to_float32(raw_bytes)
        except AudioValidationError as exc:
            await _send_ws_error(self._websocket, "invalid_pcm", exc.message)
            return True

        self._total_samples += samples.size
        if self._total_samples > self._max_samples:
            await _send_ws_error(
                self._websocket,
                "audio_too_long",
                f"Durée maximale atteinte ({self._cfg.max_audio_seconds} s).",
            )
            return False

        partial = await asyncio.to_thread(self._session.feed, samples)
        if partial is not None:
            self._seq += 1
            await _send_ws_json(
                self._websocket,
                {"type": "partial", "text": partial, "seq": self._seq},
            )
        return True

    async def run(self) -> None:
        try:
            while True:
                try:
                    message = await asyncio.wait_for(
                        self._websocket.receive(),
                        timeout=self._cfg.ws_idle_timeout_seconds,
                    )
                except asyncio.TimeoutError:
                    await _send_ws_error(
                        self._websocket,
                        "idle_timeout",
                        "Flux vocal fermé après inactivité.",
                    )
                    break

                if message.get("type") == "websocket.disconnect":
                    break
                if message.get("text") is not None and not await self._handle_text_message(message["text"]):
                    break
                if message.get("bytes") is not None and not await self._handle_bytes_message(message["bytes"]):
                    break
        except WebSocketDisconnect:
            pass
        finally:
            if self._session is not None:
                self._session.close()


def create_stt_app(
    *,
    engine: SttEngineProtocol | None = None,
    settings: SttSettings | None = None,
    eager_load: bool = True,
) -> FastAPI:
    cfg = settings or SttSettings.from_env()
    stt_engine: SttEngineProtocol = engine or NemoSttEngine(cfg)
    stream_semaphore = asyncio.Semaphore(cfg.max_concurrent_streams)
    active_streams = 0

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        if eager_load:
            await asyncio.to_thread(stt_engine.load)
        yield

    app = FastAPI(title="Service interne STT", docs_url=None, redoc_url=None, lifespan=lifespan)

    @app.get("/health")
    async def health() -> dict[str, Any]:
        return {
            "status": "ok" if stt_engine.loaded else "loading",
            "model": stt_engine.model_id,
            "device": stt_engine.device,
            "loaded": stt_engine.loaded,
            "streaming": True,
            "streaming_mode": stt_engine.streaming_mode,
            "active_streams": active_streams,
        }

    @app.post("/stt")
    async def stt_batch(
        file: UploadFile = File(...),
        language: str = Form("auto"),
    ) -> JSONResponse:
        return await _transcribe_batch(stt_engine, cfg, file, language)

    @app.websocket("/stt/stream")
    async def stt_stream(websocket: WebSocket) -> None:
        nonlocal active_streams

        if stream_semaphore.locked():
            await _reject_busy_stream(websocket)
            return

        await stream_semaphore.acquire()
        active_streams += 1
        await websocket.accept()

        try:
            runner = _SttStreamRunner(websocket, stt_engine, cfg)
            await runner.run()
        finally:
            active_streams -= 1
            stream_semaphore.release()
            try:
                await websocket.close()
            except Exception:
                pass

    return app


if __name__ != "__main__":
    import os

    if os.environ.get("STT_EAGER_APP") == "1":
        app = create_stt_app()
