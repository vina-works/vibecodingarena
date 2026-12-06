"""Client de test end-to-end pour WS /stt/stream et POST /ocr.

Simule un micro en envoyant un fichier WAV découpé en blocs PCM 16 kHz mono
et mesure la latence de chaque réponse partielle puis finale.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import sys
import time
from pathlib import Path
from urllib.parse import urlparse, urlunparse

import httpx
import numpy as np
import soundfile as sf
import websockets

from common.audio import TARGET_SAMPLE_RATE, decode_wav_to_mono_16k


async def run_stt_stream(
    *,
    base_url: str,
    api_key: str,
    wav_path: Path,
    language: str,
    chunk_ms: int,
    realtime: bool,
) -> None:
    raw = wav_path.read_bytes()
    audio_f32 = decode_wav_to_mono_16k(raw)
    pcm_i16 = np.clip(audio_f32 * 32767.0, -32768, 32767).astype("<i2")
    pcm_bytes = pcm_i16.tobytes()

    parsed = urlparse(base_url)
    ws_scheme = "ws" if (parsed.scheme == "http" and (parsed.hostname or "").lower() in {"127.0.0.1", "localhost", "::1"}) else "wss"
    ws_path = parsed.path.rstrip("/") + "/stt/stream"
    ws_url = urlunparse(parsed._replace(scheme=ws_scheme, path=ws_path))
    bytes_per_chunk = int(TARGET_SAMPLE_RATE * (chunk_ms / 1000.0)) * 2

    print(f"[WS] Connexion à {ws_url} ({len(pcm_bytes)} octets PCM, blocs de {chunk_ms} ms)...")
    t0 = time.perf_counter()
    partial_times: list[float] = []

    async with websockets.connect(ws_url, additional_headers={"X-API-Key": api_key}) as ws:
        await ws.send(
            json.dumps(
                {
                    "type": "start",
                    "language": language,
                    "sample_rate": TARGET_SAMPLE_RATE,
                    "encoding": "pcm_s16le",
                }
            )
        )
        ready = json.loads(await ws.recv())
        print(f"[WS] Ready: {ready}")

        async def receiver() -> float | None:
            first_ms: float | None = None
            async for frame in ws:
                elapsed_ms = (time.perf_counter() - t0) * 1000.0
                msg = json.loads(frame)
                if msg.get("type") == "partial":
                    if first_ms is None:
                        first_ms = elapsed_ms
                    partial_times.append(elapsed_ms)
                    print(f"  [partial #{msg.get('seq')} @ {elapsed_ms:6.0f} ms] {msg.get('text')}")
                elif msg.get("type") == "final":
                    print(f"  [final @ {elapsed_ms:6.0f} ms] {msg.get('text')}")
                else:
                    print(f"  [msg @ {elapsed_ms:6.0f} ms] {msg}")
            return first_ms

        recv_task = asyncio.create_task(receiver())
        for offset in range(0, len(pcm_bytes), bytes_per_chunk):
            await ws.send(pcm_bytes[offset : offset + bytes_per_chunk])
            if realtime:
                await asyncio.sleep(chunk_ms / 1000.0)

        await ws.send(json.dumps({"type": "end"}))
        first_partial_ms = await recv_task

    print(
        f"[WS] Terminé : {len(partial_times)} partiels, "
        f"premier partiel à {first_partial_ms:.0f} ms" if first_partial_ms is not None else "[WS] Terminé sans partiel"
    )


def run_ocr(base_url: str, api_key: str, image_path: Path) -> None:
    url = base_url.rstrip("/") + "/ocr"
    t0 = time.perf_counter()
    with image_path.open("rb") as f:
        resp = httpx.post(
            url,
            headers={"X-API-Key": api_key},
            files={"file": (image_path.name, f, "image/png")},
            timeout=120.0,
        )
    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    print(f"[OCR] HTTP {resp.status_code} en {elapsed_ms:.0f} ms")
    print(resp.text)


def main() -> int:
    parser = argparse.ArgumentParser(description="Test live STT streaming et OCR.")
    parser.add_argument("--url", default="http://100.117.32.27:8010")
    parser.add_argument("--wav", type=Path, help="Fichier WAV pour tester WS /stt/stream")
    parser.add_argument("--image", type=Path, help="Fichier image pour tester POST /ocr")
    parser.add_argument("--language", default="fr-FR")
    parser.add_argument("--chunk-ms", type=int, default=320)
    parser.add_argument("--no-realtime", action="store_true", help="Envoie les blocs sans pause temps réel")
    args = parser.parse_args()

    api_key = os.environ.get("API_KEY", "").strip()
    if not api_key:
        print("Définis la variable d'environnement API_KEY avant de lancer ce script.", file=sys.stderr)
        return 1

    if args.wav:
        asyncio.run(
            run_stt_stream(
                base_url=args.url,
                api_key=api_key,
                wav_path=args.wav,
                language=args.language,
                chunk_ms=args.chunk_ms,
                realtime=not args.no_realtime,
            )
        )
    if args.image:
        run_ocr(args.url, api_key, args.image)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
