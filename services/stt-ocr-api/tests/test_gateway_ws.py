"""Tests du service STT (batch + WebSocket streaming) et OCR avec de faux moteurs."""

from __future__ import annotations

import io
import json

import numpy as np
import soundfile as sf
from fastapi.testclient import TestClient
from PIL import Image

from common.config import OcrSettings, SttSettings
from ocr.main import create_ocr_app
from stt.main import create_stt_app


class _FakeStreamSession:
    def __init__(self, language: str) -> None:
        self.language = language
        self.chunks = 0
        self.closed = False

    def feed(self, pcm_float32_16k: np.ndarray) -> str | None:
        self.chunks += 1
        return f"partiel-{self.chunks}-{self.language}"

    def finish(self) -> str:
        self.closed = True
        return f"final-{self.chunks}-{self.language}"

    def close(self) -> None:
        self.closed = True


class _FakeSttEngine:
    loaded = True
    device = "cuda:0"
    model_id = "fake/nemotron"
    streaming_mode = "fake_streaming"

    def load(self) -> None:
        pass

    def transcribe_wav(self, audio_16k: np.ndarray, language: str = "auto") -> str:
        return f"bonjour ({language}, {audio_16k.shape[0]} samples)"

    def create_stream_session(self, language: str = "auto") -> _FakeStreamSession:
        return _FakeStreamSession(language)


class _FakeOcrEngine:
    loaded = True
    device = "cuda:0"
    model_id = "fake/glm-ocr"

    def load(self) -> None:
        pass

    def extract_text(self, image: Image.Image) -> str:
        return f"Facture {image.width}x{image.height}"


def _make_wav() -> bytes:
    buf = io.BytesIO()
    sf.write(buf, np.zeros(1600, dtype=np.float32), 16000, format="WAV", subtype="PCM_16")
    return buf.getvalue()


def _make_png() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (64, 32), color=(255, 255, 255)).save(buf, format="PNG")
    return buf.getvalue()


def test_stt_batch_and_validation() -> None:
    app = create_stt_app(engine=_FakeSttEngine(), settings=SttSettings(max_audio_seconds=10), eager_load=False)
    client = TestClient(app)

    r_ok = client.post("/stt", files={"file": ("test.wav", _make_wav(), "audio/wav")}, data={"language": "fr-FR"})
    assert r_ok.status_code == 200
    assert "fr-FR" in r_ok.json()["text"]

    r_bad_lang = client.post(
        "/stt",
        files={"file": ("test.wav", _make_wav(), "audio/wav")},
        data={"language": "invalid lang!"},
    )
    assert r_bad_lang.status_code == 422

    r_bad_fmt = client.post("/stt", files={"file": ("test.mp3", b"ID3fake", "audio/mpeg")})
    assert r_bad_fmt.status_code == 415


def test_stt_websocket_streaming_flow() -> None:
    app = create_stt_app(engine=_FakeSttEngine(), settings=SttSettings(max_audio_seconds=2), eager_load=False)
    client = TestClient(app)

    pcm_chunk = np.zeros(3200, dtype="<i2").tobytes()  # 200 ms à 16 kHz

    with client.websocket_connect("/stt/stream") as ws:
        ws.send_text(json.dumps({"type": "start", "language": "fr-FR", "sample_rate": 16000, "encoding": "pcm_s16le"}))
        ready = json.loads(ws.receive_text())
        assert ready == {"type": "ready", "language": "fr-FR"}

        ws.send_bytes(pcm_chunk)
        p1 = json.loads(ws.receive_text())
        assert p1 == {"type": "partial", "text": "partiel-1-fr-FR", "seq": 1}

        ws.send_bytes(pcm_chunk)
        p2 = json.loads(ws.receive_text())
        assert p2 == {"type": "partial", "text": "partiel-2-fr-FR", "seq": 2}

        ws.send_text(json.dumps({"type": "end"}))
        final = json.loads(ws.receive_text())
        assert final == {"type": "final", "text": "final-2-fr-FR"}


def test_stt_websocket_enforces_max_duration() -> None:
    app = create_stt_app(engine=_FakeSttEngine(), settings=SttSettings(max_audio_seconds=1), eager_load=False)
    client = TestClient(app)

    # 1,5 s d'audio en une trame (> limite 1 s)
    too_long = np.zeros(24000, dtype="<i2").tobytes()
    with client.websocket_connect("/stt/stream") as ws:
        ws.send_text(json.dumps({"type": "start", "language": "fr-FR"}))
        assert json.loads(ws.receive_text())["type"] == "ready"
        ws.send_bytes(too_long)
        err = json.loads(ws.receive_text())
        assert err["type"] == "error"
        assert err["code"] == "audio_too_long"


def test_ocr_route_and_validation() -> None:
    app = create_ocr_app(engine=_FakeOcrEngine(), settings=OcrSettings(max_image_pixels=10_000), eager_load=False)
    client = TestClient(app)

    r_ok = client.post("/ocr", files={"file": ("facture.png", _make_png(), "image/png")})
    assert r_ok.status_code == 200
    assert r_ok.json() == {"text": "Facture 64x32"}

    r_bad = client.post("/ocr", files={"file": ("test.wav", _make_wav(), "audio/wav")})
    assert r_bad.status_code == 415
