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
        try:
            lang = validate_language(language)
            raw = await file.read()
            audio_16k = decode_wav_to_mono_16k(raw, max_seconds=cfg.max_audio_seconds)
        except AudioValidationError as exc:
            return JSONResponse(status_code=exc.status_code, content={"detail": exc.message})

        try:
            text = await asyncio.to_thread(stt_engine.transcribe_wav, audio_16k, lang)
        except AudioValidationError as exc:
            return JSONResponse(status_code=exc.status_code, content={"detail": exc.message})
        return JSONResponse(status_code=200, content={"text": text})

    @app.websocket("/stt/stream")
    async def stt_stream(websocket: WebSocket) -> None:
        nonlocal active_streams

        if stream_semaphore.locked():
            await websocket.accept()
            await websocket.send_text(
                json.dumps(
                    {
                        "type": "error",
                        "code": "busy",
                        "message": "Trop de flux vocaux simultanés, réessaie dans un instant.",
                    },
                    ensure_ascii=False,
                )
            )
            await websocket.close(code=1013, reason="Service occupé.")
            return

        await stream_semaphore.acquire()
        active_streams += 1
        session = None
        await websocket.accept()

        try:
            language = "auto"
            total_samples = 0
            max_samples = cfg.max_audio_seconds * TARGET_SAMPLE_RATE
            seq = 0

            while True:
                try:
                    message = await asyncio.wait_for(
                        websocket.receive(),
                        timeout=cfg.ws_idle_timeout_seconds,
                    )
                except asyncio.TimeoutError:
                    await websocket.send_text(
                        json.dumps(
                            {
                                "type": "error",
                                "code": "idle_timeout",
                                "message": "Flux vocal fermé après inactivité.",
                            },
                            ensure_ascii=False,
                        )
                    )
                    break

                if message.get("type") == "websocket.disconnect":
                    break

                if message.get("text") is not None:
                    try:
                        payload = json.loads(message["text"])
                    except json.JSONDecodeError:
                        await websocket.send_text(
                            json.dumps(
                                {
                                    "type": "error",
                                    "code": "invalid_json",
                                    "message": "Message de contrôle JSON invalide.",
                                },
                                ensure_ascii=False,
                            )
                        )
                        continue

                    msg_type = payload.get("type")
                    if msg_type == "start":
                        try:
                            language = validate_language(payload.get("language", "auto"))
                            sample_rate = int(payload.get("sample_rate", TARGET_SAMPLE_RATE))
                            encoding = str(payload.get("encoding", "pcm_s16le"))
                            if sample_rate != TARGET_SAMPLE_RATE or encoding != "pcm_s16le":
                                raise AudioValidationError(
                                    422,
                                    "Format attendu : pcm_s16le mono 16000 Hz.",
                                )
                        except (AudioValidationError, ValueError) as exc:
                            msg = exc.message if isinstance(exc, AudioValidationError) else "Paramètres start invalides."
                            await websocket.send_text(
                                json.dumps(
                                    {"type": "error", "code": "invalid_config", "message": msg},
                                    ensure_ascii=False,
                                )
                            )
                            await websocket.close(code=1008)
                            return

                        try:
                            session = await asyncio.to_thread(stt_engine.create_stream_session, language)
                        except AudioValidationError as exc:
                            await websocket.send_text(
                                json.dumps(
                                    {"type": "error", "code": "invalid_config", "message": exc.message},
                                    ensure_ascii=False,
                                )
                            )
                            await websocket.close(code=1008)
                            return
                        await websocket.send_text(
                            json.dumps({"type": "ready", "language": language}, ensure_ascii=False)
                        )
                        continue

                    if msg_type == "end":
                        final_text = ""
                        if session is not None:
                            final_text = await asyncio.to_thread(session.finish)
                        await websocket.send_text(
                            json.dumps({"type": "final", "text": final_text}, ensure_ascii=False)
                        )
                        break

                if message.get("bytes") is not None:
                    if session is None:
                        session = await asyncio.to_thread(stt_engine.create_stream_session, language)

                    try:
                        samples = pcm_s16le_bytes_to_float32(message["bytes"])
                    except AudioValidationError as exc:
                        await websocket.send_text(
                            json.dumps(
                                {"type": "error", "code": "invalid_pcm", "message": exc.message},
                                ensure_ascii=False,
                            )
                        )
                        continue

                    total_samples += samples.size
                    if total_samples > max_samples:
                        await websocket.send_text(
                            json.dumps(
                                {
                                    "type": "error",
                                    "code": "audio_too_long",
                                    "message": f"Durée maximale atteinte ({cfg.max_audio_seconds} s).",
                                },
                                ensure_ascii=False,
                            )
                        )
                        break

                    partial = await asyncio.to_thread(session.feed, samples)
                    if partial is not None:
                        seq += 1
                        await websocket.send_text(
                            json.dumps(
                                {"type": "partial", "text": partial, "seq": seq},
                                ensure_ascii=False,
                            )
                        )
        except WebSocketDisconnect:
            pass
        finally:
            if session is not None:
                session.close()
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
