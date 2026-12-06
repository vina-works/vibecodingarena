"""Moteur GLM-OCR chargé en permanence sur GPU 0 (RTX 4090) en bfloat16."""

from __future__ import annotations

import logging
import os
import threading
from typing import Any, Protocol

from PIL import Image

from common.config import OcrSettings

logger = logging.getLogger("stt_ocr.ocr.engine")


class OcrEngineProtocol(Protocol):
    """Contrat du moteur OCR injectable dans les tests."""

    @property
    def loaded(self) -> bool: ...

    @property
    def device(self) -> str: ...

    @property
    def model_id(self) -> str: ...

    def load(self) -> None: ...

    def extract_text(self, image: Image.Image) -> str: ...


def _resolve_torch_dtype(torch_mod: Any, name: str) -> Any:
    mapping = {
        "bfloat16": torch_mod.bfloat16,
        "float16": torch_mod.float16,
        "float32": torch_mod.float32,
    }
    if name not in mapping:
        raise ValueError(f"Type OCR_DTYPE non pris en charge : {name}")
    return mapping[name]


class GlmOcrEngine:
    """Moteur GLM-OCR via transformers 5.26.0 sur CUDA."""

    def __init__(self, settings: OcrSettings) -> None:
        self.settings = settings
        self._model: Any = None
        self._processor: Any = None
        self._torch: Any = None
        self._lock = threading.Lock()

    @property
    def loaded(self) -> bool:
        return self._model is not None and self._processor is not None

    @property
    def device(self) -> str:
        return self.settings.device

    @property
    def model_id(self) -> str:
        return self.settings.model_id

    def load(self) -> None:
        if self.loaded:
            return

        import torch
        from transformers import AutoModelForImageTextToText, AutoProcessor

        self._torch = torch
        if self.settings.device.startswith("cuda") and not torch.cuda.is_available():
            raise RuntimeError("CUDA est indisponible dans l'environnement OCR.")

        offline = os.environ.get("HF_HUB_OFFLINE", "0") == "1"
        dtype = _resolve_torch_dtype(torch, self.settings.dtype)

        self._processor = AutoProcessor.from_pretrained(
            self.settings.model_id,
            revision=self.settings.model_revision,
            local_files_only=offline,
        )
        self._model = AutoModelForImageTextToText.from_pretrained(
            self.settings.model_id,
            revision=self.settings.model_revision,
            dtype=dtype,
            local_files_only=offline,
        ).to(self.settings.device)
        self._model.eval()
        logger.info("Modèle OCR chargé sur %s (%s).", self.settings.device, self.settings.dtype)

    def extract_text(self, image: Image.Image) -> str:
        if not self.loaded:
            self.load()
        assert self._model is not None
        assert self._processor is not None
        assert self._torch is not None

        messages = [
            {
                "role": "user",
                "content": [
                    {"type": "image", "image": image},
                    {"type": "text", "text": "Text Recognition:"},
                ],
            }
        ]

        with self._lock:
            inputs = self._processor.apply_chat_template(
                messages,
                tokenize=True,
                add_generation_prompt=True,
                return_dict=True,
                return_tensors="pt",
            ).to(self._model.device)
            inputs.pop("token_type_ids", None)

            with self._torch.inference_mode():
                generated_ids = self._model.generate(
                    **inputs,
                    max_new_tokens=self.settings.max_new_tokens,
                )

            prompt_len = inputs["input_ids"].shape[1]
            decoded = self._processor.decode(
                generated_ids[0][prompt_len:],
                skip_special_tokens=True,
            )
            return decoded.strip()
