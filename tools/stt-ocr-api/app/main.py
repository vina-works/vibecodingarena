"""API HTTP locale : POST /stt (audio WAV -> texte) et POST /ocr (image -> texte).

Les fichiers sont verifies avant la file d'attente (en-tete seulement, memoire
constante), puis decodes dans le thread de travail, une requete a la fois :
le decodage d'un gros fichier ne s'ajoute jamais a une inference en cours.
"""
import asyncio
import math
import re
import time
from contextlib import asynccontextmanager

import numpy as np
import soundfile as sf
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from PIL import Image, ImageOps, UnidentifiedImageError

from . import config
from .guard import Guard
from .models import Busy, ModelManager

SAMPLE_RATE = 16000
# Au-dela, le filtre de reechantillonnage de scipy devient enorme (frequence premiere).
MAX_RESAMPLE_FACTOR = 1000
MAX_SAMPLE_RATE = 384_000
LANGUAGE_RE = re.compile(r"auto|[A-Za-z]{2,3}(-[A-Za-z]{2,4})?")
IMAGE_FORMATS = ["PNG", "JPEG", "WEBP", "TIFF", "BMP", "GIF"]
IMAGE_ERRORS = (UnidentifiedImageError, OSError, ValueError, SyntaxError, EOFError,
                Image.DecompressionBombError)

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


# --- Audio -----------------------------------------------------------------

def _check_wav(upload: UploadFile) -> None:
    """Verifie l'en-tete du WAV sans lire les echantillons."""
    try:
        with sf.SoundFile(upload.file) as f:
            if f.format != "WAV":
                raise HTTPException(415, "Le fichier doit etre un WAV.")
            rate = f.samplerate
            if rate <= 0 or rate > MAX_SAMPLE_RATE:
                raise HTTPException(415, "Frequence d'echantillonnage non prise en charge.")
            g = math.gcd(rate, SAMPLE_RATE)
            if max(rate // g, SAMPLE_RATE // g) > MAX_RESAMPLE_FACTOR:
                raise HTTPException(415, "Frequence d'echantillonnage non prise en charge.")
            if f.frames / rate > config.MAX_AUDIO_SECONDS:
                raise HTTPException(
                    413, f"Audio trop long (maximum {config.MAX_AUDIO_SECONDS} secondes)."
                )
    except sf.LibsndfileError:
        raise HTTPException(415, "Fichier audio illisible : envoie un WAV valide.")
    finally:
        upload.file.seek(0)


def _decode_wav(upload: UploadFile) -> np.ndarray:
    """Lit le WAV en mono 16 kHz. Lourd en memoire : a lancer dans le verrou."""
    from scipy.signal import resample_poly

    try:
        data, rate = sf.read(upload.file, dtype="float32", always_2d=True)
    except sf.LibsndfileError:
        raise HTTPException(415, "Fichier audio illisible : envoie un WAV valide.")
    audio = data.mean(axis=1)
    if rate != SAMPLE_RATE:
        g = math.gcd(rate, SAMPLE_RATE)
        audio = resample_poly(audio, SAMPLE_RATE // g, rate // g).astype(np.float32)
    return audio


def _asr_infer(bundle, audio: np.ndarray, language: str) -> str:
    import torch

    proc, model = bundle
    try:
        inputs = proc(audio, sampling_rate=SAMPLE_RATE, language=language, return_tensors="pt")
    except ValueError:
        raise HTTPException(422, "Langue non prise en charge par le modele.")
    inputs.to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        out = model.generate(**inputs, return_dict_in_generate=True)
    text = proc.decode(out.sequences, skip_special_tokens=True)
    if isinstance(text, list):
        text = " ".join(text)
    return text.strip()


# --- Image -----------------------------------------------------------------

def _check_image(upload: UploadFile) -> None:
    """Verifie le format et la taille de l'image sans la decoder."""
    try:
        img = Image.open(upload.file, formats=IMAGE_FORMATS)
        if img.width * img.height > config.MAX_IMAGE_PIXELS:
            raise HTTPException(413, "Image trop grande (trop de pixels).")
    except IMAGE_ERRORS:
        raise HTTPException(415, "Fichier image illisible.")
    finally:
        upload.file.seek(0)


def _decode_image(upload: UploadFile) -> Image.Image:
    """Decode l'image en RGB, orientation EXIF appliquee. Lourd : dans le verrou."""
    try:
        img = Image.open(upload.file, formats=IMAGE_FORMATS)
        img.load()
        return ImageOps.exif_transpose(img).convert("RGB")
    except IMAGE_ERRORS:
        raise HTTPException(415, "Fichier image illisible.")


def _ocr_infer(bundle, image: Image.Image) -> tuple[str, bool]:
    """Retourne le texte et un indicateur de troncature (limite de jetons ou de temps)."""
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
    started = time.monotonic()
    with torch.inference_mode():
        out = model.generate(
            **inputs,
            max_new_tokens=config.OCR_MAX_NEW_TOKENS,
            max_time=config.OCR_MAX_SECONDS,
            do_sample=False,
        )
    new_tokens = out[0][inputs["input_ids"].shape[1]:]
    truncated = (
        len(new_tokens) >= config.OCR_MAX_NEW_TOKENS
        or time.monotonic() - started >= config.OCR_MAX_SECONDS
    )
    return proc.decode(new_tokens, skip_special_tokens=True).strip(), truncated


# --- Routes ----------------------------------------------------------------

async def _run(name, job):
    try:
        return await manager.run(name, job)
    except Busy:
        raise HTTPException(503, "Serveur occupe, reessaie dans un instant.",
                            headers={"Retry-After": "30"})


@app.post("/stt")
async def stt(file: UploadFile = File(...), language: str = Form("auto")):
    if not LANGUAGE_RE.fullmatch(language):
        raise HTTPException(422, "Langue invalide (exemples : auto, fr-FR, en-US).")
    await asyncio.to_thread(_check_wav, file)

    def job(bundle):
        return _asr_infer(bundle, _decode_wav(file), language)

    return {"text": await _run("asr", job)}


@app.post("/ocr")
async def ocr(file: UploadFile = File(...)):
    await asyncio.to_thread(_check_image, file)

    def job(bundle):
        return _ocr_infer(bundle, _decode_image(file))

    text, truncated = await _run("ocr", job)
    # Le champ n'apparait que si le texte est coupe, pour ne pas changer le contrat.
    return {"text": text, "truncated": True} if truncated else {"text": text}
