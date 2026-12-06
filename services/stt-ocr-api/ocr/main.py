"""Application FastAPI interne du service OCR (:8012)."""

from __future__ import annotations

import asyncio
from contextlib import asynccontextmanager
from typing import Any

from fastapi import FastAPI, File, UploadFile
from fastapi.responses import JSONResponse

from common.config import OcrSettings
from common.image import ImageValidationError, decode_and_validate_image
from ocr.engine import GlmOcrEngine, OcrEngineProtocol


def create_ocr_app(
    *,
    engine: OcrEngineProtocol | None = None,
    settings: OcrSettings | None = None,
    eager_load: bool = True,
) -> FastAPI:
    cfg = settings or OcrSettings.from_env()
    ocr_engine: OcrEngineProtocol = engine or GlmOcrEngine(cfg)

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        if eager_load:
            await asyncio.to_thread(ocr_engine.load)
        yield

    app = FastAPI(title="Service interne OCR", docs_url=None, redoc_url=None, lifespan=lifespan)

    @app.get("/health")
    async def health() -> dict[str, Any]:
        return {
            "status": "ok" if ocr_engine.loaded else "loading",
            "model": ocr_engine.model_id,
            "device": ocr_engine.device,
            "loaded": ocr_engine.loaded,
        }

    @app.post("/ocr")
    async def ocr_route(file: UploadFile = File(...)) -> JSONResponse:
        raw = await file.read()
        try:
            image = decode_and_validate_image(raw, max_pixels=cfg.max_image_pixels)
        except ImageValidationError as exc:
            return JSONResponse(status_code=exc.status_code, content={"detail": exc.message})

        text = await asyncio.to_thread(ocr_engine.extract_text, image)
        return JSONResponse(status_code=200, content={"text": text})

    return app


if __name__ != "__main__":
    import os

    if os.environ.get("OCR_EAGER_APP") == "1":
        app = create_ocr_app()
