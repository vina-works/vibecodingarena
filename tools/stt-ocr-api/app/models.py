"""Chargement des modeles, un seul a la fois en memoire.

Le serveur n'a pas assez de RAM pour garder les deux modeles (voir README).
Le gestionnaire charge le modele demande, decharge l'autre, et decharge aussi
le modele apres un temps d'inactivite.
"""
import asyncio
import ctypes
import gc
import time

from . import config


def _release_memory() -> None:
    gc.collect()
    try:
        ctypes.CDLL("libc.so.6").malloc_trim(0)
    except OSError:
        pass


def _load_asr():
    import torch
    from transformers import AutoModelForRNNT, AutoProcessor

    proc = AutoProcessor.from_pretrained(config.ASR_MODEL_ID, revision=config.ASR_REVISION)
    model = AutoModelForRNNT.from_pretrained(
        config.ASR_MODEL_ID, revision=config.ASR_REVISION, dtype=torch.float32
    ).eval()
    return proc, model


def _load_ocr():
    import torch
    from transformers import AutoProcessor, GlmOcrForConditionalGeneration

    dtype = torch.bfloat16 if config.OCR_DTYPE == "bfloat16" else torch.float32
    proc = AutoProcessor.from_pretrained(config.OCR_MODEL_ID, revision=config.OCR_REVISION)
    model = GlmOcrForConditionalGeneration.from_pretrained(
        config.OCR_MODEL_ID, revision=config.OCR_REVISION, dtype=dtype
    ).eval()
    return proc, model


_LOADERS = {"asr": _load_asr, "ocr": _load_ocr}


class Busy(Exception):
    """Trop de requetes en attente."""


class ModelManager:
    def __init__(self) -> None:
        self._lock = asyncio.Lock()  # une seule inference a la fois
        self._waiting = 0
        self._name: str | None = None
        self._bundle = None
        self._last_used = time.monotonic()

    @property
    def loaded(self) -> str | None:
        return self._name

    def _ensure(self, name: str):
        if self._name != name:
            self._unload()
            self._bundle = _LOADERS[name]()
            self._name = name
        return self._bundle

    def _unload(self) -> None:
        self._bundle = None
        self._name = None
        _release_memory()

    async def run(self, name: str, job):
        """Execute job(bundle) dans un thread, apres chargement du modele `name`.

        Le verrou reste pris tant que le thread tourne, meme si le client
        abandonne : un thread d'inference ne peut pas etre interrompu, et un
        second modele charge en parallele depasserait le plafond de memoire.
        """
        if self._waiting >= config.MAX_PENDING:
            raise Busy()
        self._waiting += 1
        try:
            await self._lock.acquire()
        finally:
            self._waiting -= 1
        try:
            task = asyncio.ensure_future(asyncio.to_thread(self._call, name, job))
        except BaseException:
            self._lock.release()
            raise
        task.add_done_callback(self._release)
        return await asyncio.shield(task)

    def _release(self, task: "asyncio.Future") -> None:
        if not task.cancelled():
            task.exception()  # marque l'erreur comme lue, elle est deja renvoyee a l'appelant
        self._last_used = time.monotonic()
        self._lock.release()

    def _call(self, name, job):
        return job(self._ensure(name))

    async def idle_watcher(self) -> None:
        if config.IDLE_UNLOAD_SECONDS <= 0:
            return
        while True:
            await asyncio.sleep(15)
            idle = time.monotonic() - self._last_used
            if self._name and idle > config.IDLE_UNLOAD_SECONDS and not self._lock.locked():
                async with self._lock:
                    await asyncio.to_thread(self._unload)
