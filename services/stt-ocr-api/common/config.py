"""Configuration lue depuis l'environnement pour les services STT, OCR et passerelle."""

from __future__ import annotations

import os
from dataclasses import dataclass

from gateway.tokens import validate_secret_setting

DEFAULT_STT_MODEL_ID = "nvidia/nemotron-3.5-asr-streaming-0.6b"
DEFAULT_STT_MODEL_REVISION = "ea30d66debe3740a08b573244286791d423d6b3e"

DEFAULT_OCR_MODEL_ID = "zai-org/GLM-OCR"
DEFAULT_OCR_MODEL_REVISION = "2e85a62840ccac27daa451df36c736c4636b8628"

DEFAULT_DEVICE = "cuda:0"
DEFAULT_DTYPE = "bfloat16"


def _int_env(name: str, default: int) -> int:
    raw = os.environ.get(name)
    if raw is None or raw.strip() == "":
        return default
    return int(raw)


def validate_api_key_setting(api_key: str) -> bytes:
    """Valide la clé API au démarrage et retourne sa forme en octets ASCII."""
    return validate_secret_setting(api_key, env_name="API_KEY")


def _origins_env(name: str, default: tuple[str, ...] = ("*",)) -> tuple[str, ...]:
    raw = os.environ.get(name)
    if raw is None or raw.strip() == "":
        return default
    origins = tuple(item.strip() for item in raw.split(",") if item.strip())
    return origins or default


@dataclass(frozen=True)
class GatewaySettings:
    api_key_bytes: bytes | None = None
    media_token_secret_bytes: bytes | None = None
    stt_upstream_url: str = "http://127.0.0.1:8011"
    ocr_upstream_url: str = "http://127.0.0.1:8012"
    max_upload_bytes: int = 20 * 1024 * 1024
    max_pending: int = 6
    upstream_timeout_seconds: float = 180.0
    ws_auth_timeout_seconds: float = 5.0
    cors_allow_origins: tuple[str, ...] = ("*",)

    @classmethod
    def from_env(cls) -> GatewaySettings:
        api_key = os.environ.get("API_KEY", "").strip()
        media_secret = os.environ.get("MEDIA_TOKEN_SECRET", "").strip()
        api_key_bytes = validate_api_key_setting(api_key) if api_key else None
        media_secret_bytes = (
            validate_secret_setting(media_secret, env_name="MEDIA_TOKEN_SECRET")
            if media_secret
            else None
        )
        if api_key_bytes is None and media_secret_bytes is None:
            raise ValueError("Définir au moins API_KEY ou MEDIA_TOKEN_SECRET.")
        return cls(
            api_key_bytes=api_key_bytes,
            media_token_secret_bytes=media_secret_bytes,
            stt_upstream_url=os.environ.get("STT_UPSTREAM_URL", "http://127.0.0.1:8011").rstrip("/"),
            ocr_upstream_url=os.environ.get("OCR_UPSTREAM_URL", "http://127.0.0.1:8012").rstrip("/"),
            max_upload_bytes=_int_env("MAX_UPLOAD_BYTES", 20 * 1024 * 1024),
            max_pending=_int_env("MAX_PENDING", 6),
            upstream_timeout_seconds=float(os.environ.get("UPSTREAM_TIMEOUT_SECONDS", "180")),
            ws_auth_timeout_seconds=float(os.environ.get("WS_AUTH_TIMEOUT_SECONDS", "5")),
            cors_allow_origins=_origins_env("CORS_ALLOW_ORIGINS"),
        )


@dataclass(frozen=True)
class SttSettings:
    model_id: str = DEFAULT_STT_MODEL_ID
    model_revision: str = DEFAULT_STT_MODEL_REVISION
    device: str = DEFAULT_DEVICE
    dtype: str = DEFAULT_DTYPE
    max_audio_seconds: int = 300
    ws_idle_timeout_seconds: float = 30.0
    max_concurrent_streams: int = 4
    stream_chunk_ms: int = 560

    @classmethod
    def from_env(cls) -> SttSettings:
        return cls(
            model_id=os.environ.get("STT_MODEL_ID", DEFAULT_STT_MODEL_ID),
            model_revision=os.environ.get("STT_MODEL_REVISION", DEFAULT_STT_MODEL_REVISION),
            device=os.environ.get("STT_DEVICE", DEFAULT_DEVICE),
            dtype=os.environ.get("STT_DTYPE", DEFAULT_DTYPE),
            max_audio_seconds=_int_env("MAX_AUDIO_SECONDS", 300),
            ws_idle_timeout_seconds=float(os.environ.get("WS_IDLE_TIMEOUT_SECONDS", "30")),
            max_concurrent_streams=_int_env("MAX_CONCURRENT_STREAMS", 4),
            stream_chunk_ms=_int_env("STT_STREAM_CHUNK_MS", 560),
        )


@dataclass(frozen=True)
class OcrSettings:
    model_id: str = DEFAULT_OCR_MODEL_ID
    model_revision: str = DEFAULT_OCR_MODEL_REVISION
    device: str = DEFAULT_DEVICE
    dtype: str = DEFAULT_DTYPE
    max_image_pixels: int = 25_000_000
    max_new_tokens: int = 4096

    @classmethod
    def from_env(cls) -> OcrSettings:
        return cls(
            model_id=os.environ.get("OCR_MODEL_ID", DEFAULT_OCR_MODEL_ID),
            model_revision=os.environ.get("OCR_MODEL_REVISION", DEFAULT_OCR_MODEL_REVISION),
            device=os.environ.get("OCR_DEVICE", DEFAULT_DEVICE),
            dtype=os.environ.get("OCR_DTYPE", DEFAULT_DTYPE),
            max_image_pixels=_int_env("MAX_IMAGE_PIXELS", 25_000_000),
            max_new_tokens=_int_env("OCR_MAX_NEW_TOKENS", 4096),
        )
