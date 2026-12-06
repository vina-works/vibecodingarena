"""Validation et normalisation audio (WAV vers float32 mono 16 kHz) et langue."""

from __future__ import annotations

import io
import math
import re

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

TARGET_SAMPLE_RATE = 16000
_LANGUAGE_RE = re.compile(r"^[a-z]{2,3}(-[A-Za-z0-9]{2,8})?$")


class AudioValidationError(Exception):
    """Erreur de validation audio avec code HTTP associé."""

    def __init__(self, status_code: int, message: str) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.message = message


def validate_language(language: str | None) -> str:
    """Valide le code langue ('auto' ou code BCP-47 simple comme 'fr-FR')."""
    if language is None or language.strip() == "":
        return "auto"
    cleaned = language.strip()
    if cleaned == "auto":
        return "auto"
    if not _LANGUAGE_RE.match(cleaned):
        raise AudioValidationError(
            422,
            "Le paramètre language est invalide (exemples attendus : auto, fr-FR, en-US).",
        )
    return cleaned


def decode_wav_to_mono_16k(raw_bytes: bytes, max_seconds: int = 300) -> np.ndarray:
    """Décode un fichier WAV en signal float32 mono 16 kHz."""
    if len(raw_bytes) < 12 or raw_bytes[:4] != b"RIFF" or raw_bytes[8:12] != b"WAVE":
        raise AudioValidationError(415, "Le fichier audio doit être au format WAV.")

    try:
        data, sample_rate = sf.read(io.BytesIO(raw_bytes), dtype="float32", always_2d=True)
    except Exception as exc:
        raise AudioValidationError(415, "Impossible de lire le fichier WAV fourni.") from exc

    if sample_rate <= 0 or data.shape[0] == 0:
        raise AudioValidationError(415, "Le fichier WAV est vide ou corrompu.")

    duration = data.shape[0] / float(sample_rate)
    if duration > max_seconds:
        raise AudioValidationError(
            413,
            f"La durée audio dépasse la limite autorisée ({max_seconds} s).",
        )

    mono = data.mean(axis=1, dtype=np.float32)

    if sample_rate != TARGET_SAMPLE_RATE:
        gcd = math.gcd(sample_rate, TARGET_SAMPLE_RATE)
        up = TARGET_SAMPLE_RATE // gcd
        down = sample_rate // gcd
        mono = resample_poly(mono, up, down).astype(np.float32, copy=False)

    return np.ascontiguousarray(mono, dtype=np.float32)


def pcm_s16le_bytes_to_float32(chunk: bytes) -> np.ndarray:
    """Convertit des octets PCM 16 bits signés little-endian en float32 [-1, 1]."""
    if len(chunk) % 2 != 0:
        raise AudioValidationError(422, "Un bloc PCM 16 bits doit contenir un nombre pair d'octets.")
    if not chunk:
        return np.empty(0, dtype=np.float32)
    samples = np.frombuffer(chunk, dtype="<i2").astype(np.float32)
    return samples / 32768.0
