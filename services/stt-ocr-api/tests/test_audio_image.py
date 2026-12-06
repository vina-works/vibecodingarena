"""Tests de validation audio (WAV, durée, resampling, langue) et image (Pillow, pixels)."""

from __future__ import annotations

import io

import numpy as np
import pytest
import soundfile as sf
from PIL import Image

from common.audio import (
    TARGET_SAMPLE_RATE,
    AudioValidationError,
    decode_wav_to_mono_16k,
    pcm_s16le_bytes_to_float32,
    validate_language,
)
from common.image import ImageValidationError, decode_and_validate_image


def _make_wav_bytes(sample_rate: int = 16000, duration_s: float = 0.5, channels: int = 1) -> bytes:
    n = int(sample_rate * duration_s)
    t = np.linspace(0.0, duration_s, n, endpoint=False, dtype=np.float32)
    wave = 0.25 * np.sin(2.0 * np.pi * 440.0 * t)
    if channels == 2:
        data = np.stack([wave, wave], axis=1)
    else:
        data = wave
    buf = io.BytesIO()
    sf.write(buf, data, sample_rate, format="WAV", subtype="PCM_16")
    return buf.getvalue()


def _make_png_bytes(width: int = 120, height: int = 80) -> bytes:
    img = Image.new("RGB", (width, height), color=(255, 255, 255))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def test_validate_language() -> None:
    assert validate_language(None) == "auto"
    assert validate_language("") == "auto"
    assert validate_language("auto") == "auto"
    assert validate_language("fr-FR") == "fr-FR"
    assert validate_language("en") == "en"

    with pytest.raises(AudioValidationError) as exc:
        validate_language("français; rm -rf /")
    assert exc.value.status_code == 422


def test_decode_wav_stereo_48k_to_mono_16k() -> None:
    raw = _make_wav_bytes(sample_rate=48000, duration_s=0.5, channels=2)
    audio = decode_wav_to_mono_16k(raw, max_seconds=10)
    assert audio.ndim == 1
    assert audio.dtype == np.float32
    assert abs(audio.shape[0] - int(TARGET_SAMPLE_RATE * 0.5)) <= 4


def test_decode_wav_rejects_non_wav_and_too_long() -> None:
    fake_mp3 = b"ID3\x03\x00\x00\x00\x00\x00\x00" + b"\x00" * 64
    with pytest.raises(AudioValidationError) as exc_mp3:
        decode_wav_to_mono_16k(fake_mp3, max_seconds=10)
    assert exc_mp3.value.status_code == 415

    long_wav = _make_wav_bytes(sample_rate=16000, duration_s=2.5)
    with pytest.raises(AudioValidationError) as exc_long:
        decode_wav_to_mono_16k(long_wav, max_seconds=2)
    assert exc_long.value.status_code == 413


def test_pcm_s16le_conversion() -> None:
    arr = np.array([0, 16384, -16384], dtype="<i2")
    out = pcm_s16le_bytes_to_float32(arr.tobytes())
    assert np.allclose(out, [0.0, 0.5, -0.5], atol=1e-4)

    with pytest.raises(AudioValidationError) as exc:
        pcm_s16le_bytes_to_float32(b"\x00\x01\x02")
    assert exc.value.status_code == 422


def test_decode_image_valid_invalid_and_too_many_pixels() -> None:
    img = decode_and_validate_image(_make_png_bytes(100, 50), max_pixels=10_000)
    assert img.size == (100, 50)
    assert img.mode == "RGB"

    # Un WAV envoyé sur /ocr doit être rejeté en 415.
    with pytest.raises(ImageValidationError) as exc_wav:
        decode_and_validate_image(_make_wav_bytes(), max_pixels=10_000)
    assert exc_wav.value.status_code == 415

    # Image dépassant max_pixels -> 413.
    with pytest.raises(ImageValidationError) as exc_big:
        decode_and_validate_image(_make_png_bytes(200, 200), max_pixels=10_000)
    assert exc_big.value.status_code == 413
