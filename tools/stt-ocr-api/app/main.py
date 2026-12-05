"""API HTTP locale : POST /stt (audio WAV -> texte) et POST /ocr (image -> texte)."""
import asyncio
import math
import re
from contextlib import asynccontextmanager

import numpy as np
import soundfile as sf
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from PIL import Image, UnidentifiedImageError

from . import config
from .guard import Guard
from .models import Busy, ModelManager

SAMPLE_RATE = 16000
LANGUAGE_RE = re.compile(r"^(auto|[A-Za-z]{2,3}(-[A-Za-z]{2,4})?)$")

manager = ModelManager()


@asynccontextmanager
async def lifespan(_: FastAPI):
    task = asyncio.create_task(manager.idle_watcher())
    yield
    task.cancel()


app = FastAPI(
    title="stt-ocr-api",
    lifespan=lifespan,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
app.add_middleware(Guard, api_key=config.load_api_key(), max_bytes=config.MAX_UPLOAD_BYTES)


@app.get("/health")
async def health():
    return {"status": "ok", "loaded": manager.loaded}


def _read_wav(upload: UploadFile) -> np.ndarray:
    from scipy.signal import resample_poly

    try:
        with sf.SoundFile(upload.file) as f:
            if f.format != "WAV":
                raise HTTPException(415, "Le fichier doit etre un WAV.")
            if f.samplerate <= 0 or f.frames / f.samplerate > config.MAX_AUDIO_SECONDS:
                raise HTTPException(
                    413, f"Audio trop long (maximum {config.MAX_AUDIO_SECONDS} secondes)."
                )
            data = f.read(dtype="float32", always_2d=True)
            rate = f.samplerate
    except sf.LibsndfileError:
        raise HTTPException(415, "Fichier audio illisible : envoie un WAV valide.")
    audio = data.mean(axis=1)
    if rate != SAMPLE_RATE:
        g = math.gcd(rate, SAMPLE_RATE)
        audio = resample_poly(audio, SAMPLE_RATE // g, rate // g).astype(np.float32)
    return audio


def _asr(bundle, audio: np.ndarray, language: str) -> str:
    import torch

    proc, model = bundle
    inputs = proc(audio, sampling_rate=SAMPLE_RATE, language=language, return_tensors="pt")
    inputs.to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        out = model.generate(**inputs, return_dict_in_generate=True)
    text = proc.decode(out.sequences, skip_special_tokens=True)
    if isinstance(text, list):
        text = " ".join(text)
    return text.strip()


def _read_image(upload: UploadFile) -> Image.Image:
    try:
        img = Image.open(upload.file)
        if img.width * img.height > config.MAX_IMAGE_PIXELS:
            raise HTTPException(413, "Image trop grande (trop de pixels).")
        img.load()
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError):
        raise HTTPException(415, "Fichier image illisible.")
    return img.convert("RGB")


def _ocr(bundle, image: Image.Image) -> str:
    import torch

    proc, model = bundle
    messages = [
        {
            "role": "user",
            "content": [
                {"type": "image", "image": image},
                {"type": "text", "text": "Text Recognition:"},
            ],
        }
    ]
    inputs = proc.apply_chat_template(
        messages, add_generation_prompt=True, tokenize=True, return_dict=True, return_tensors="pt"
    )
    inputs.pop("token_type_ids", None)
    inputs = inputs.to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        out = model.generate(
            **inputs, max_new_tokens=config.OCR_MAX_NEW_TOKENS, do_sample=False
        )
    new_tokens = out[0][inputs["input_ids"].shape[1] :]
    return proc.decode(new_tokens, skip_special_tokens=True).strip()


async def _run(name, fn, *args):
    try:
        return await manager.run(name, fn, *args)
    except Busy:
        raise HTTPException(503, "Serveur occupe, reessaie dans un instant.",
                            headers={"Retry-After": "30"})


@app.post("/stt")
async def stt(file: UploadFile = File(...), language: str = Form("auto")):
    if not LANGUAGE_RE.match(language):
        raise HTTPException(422, "Langue invalide (exemples : auto, fr-FR, en-US).")
    audio = await asyncio.to_thread(_read_wav, file)
    return {"text": await _run("asr", _asr, audio, language)}


@app.post("/ocr")
async def ocr(file: UploadFile = File(...)):
    image = await asyncio.to_thread(_read_image, file)
    return {"text": await _run("ocr", _ocr, image)}
