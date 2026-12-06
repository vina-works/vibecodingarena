"""Moteur Nemotron 3.5 ASR sur GPU avec streaming cache-aware natif NeMo."""

from __future__ import annotations

import logging
import os
import re
import tempfile
import threading
from pathlib import Path
from typing import Any, Protocol

import numpy as np
import soundfile as sf

from common.audio import TARGET_SAMPLE_RATE, AudioValidationError
from common.config import SttSettings

logger = logging.getLogger("stt_ocr.stt.engine")

_TRAILING_LANG_TAG_RE = re.compile(r"\s*<[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})?>\s*$")

# Mapping durée de bloc (ms) -> att_context_size officiel de Nemotron 3.5 ASR (trames de 80 ms).
_CHUNK_MS_TO_CONTEXT: dict[int, list[int]] = {
    80: [56, 0],
    160: [56, 1],
    320: [56, 3],
    560: [56, 6],
    1120: [56, 13],
}


def strip_language_tag(text: str) -> str:
    """Supprime l'étiquette de langue finale (ex. <fr-FR>) émise en mode auto."""
    return _TRAILING_LANG_TAG_RE.sub("", text).strip()


class StreamSessionProtocol(Protocol):
    """Contrat d'une session de transcription en streaming."""

    def feed(self, pcm_float32_16k: np.ndarray) -> str | None:
        """Ajoute des échantillons 16 kHz et retourne un texte partiel si disponible."""
        ...

    def finish(self) -> str:
        """Vide le tampon final et retourne la transcription complète."""
        ...

    def close(self) -> None:
        """Libère les ressources de la session."""
        ...


class SttEngineProtocol(Protocol):
    """Contrat du moteur STT injectable dans les tests."""

    @property
    def loaded(self) -> bool: ...

    @property
    def device(self) -> str: ...

    @property
    def model_id(self) -> str: ...

    @property
    def streaming_mode(self) -> str: ...

    def load(self) -> None: ...

    def transcribe_wav(self, audio_16k: np.ndarray, language: str = "auto") -> str: ...

    def create_stream_session(self, language: str = "auto") -> StreamSessionProtocol: ...


def _resolve_torch_dtype(torch_mod: Any, name: str) -> Any:
    mapping = {
        "bfloat16": torch_mod.bfloat16,
        "float16": torch_mod.float16,
        "float32": torch_mod.float32,
    }
    if name not in mapping:
        raise ValueError(f"Type STT_DTYPE non pris en charge : {name}")
    return mapping[name]


class _CacheAwareNemoStreamSession:
    """Session de streaming natif cache-aware NeMo (conformer_stream_step)."""

    def __init__(self, engine: NemoSttEngine, language: str) -> None:
        self._engine = engine
        self._language = language
        self._torch = engine.torch_mod
        self._dtype = engine.torch_dtype
        self._device = engine.settings.device

        # 1 trame mel = 10 ms = 160 échantillons à 16 kHz.
        self._step_samples = engine.chunk_frames * 160
        self._pending_audio = np.empty(0, dtype=np.float32)

        with engine.lock:
            c_ch, c_time, c_len = engine.model.encoder.get_initial_cache_state(batch_size=1)
        self._cache_last_channel = c_ch.to(device=self._device, dtype=self._dtype)
        self._cache_last_time = c_time.to(device=self._device, dtype=self._dtype)
        self._cache_last_channel_len = c_len.to(device=self._device)
        self._pre_cache_mel: Any = None
        self._prev_hyps: Any = None
        self._prev_pred: Any = None
        self._last_text = ""
        self._closed = False

    def _process_audio_block(self, block_f32: np.ndarray, *, is_final: bool) -> str:
        torch = self._torch
        model = self._engine.model
        pre_size = self._engine.pre_encode_cache_size
        drop_extra = self._engine.drop_extra_pre_encoded

        wav = torch.from_numpy(np.ascontiguousarray(block_f32, dtype=np.float32)).unsqueeze(0).to(self._device)
        wav_len = torch.tensor([block_f32.shape[0]], device=self._device, dtype=torch.long)

        with self._engine.lock, torch.inference_mode():
            model.set_inference_prompt(self._language)
            mel, mel_len = model.preprocessor(input_signal=wav, length=wav_len)
            valid_frames = int(mel_len[0].item())
            if valid_frames <= 0:
                return self._last_text
            mel = mel[:, :, :valid_frames].to(dtype=self._dtype)

            if self._pre_cache_mel is not None:
                mel_in = torch.cat([self._pre_cache_mel, mel], dim=-1)
                mel_in_len = torch.tensor([mel_in.shape[-1]], device=self._device, dtype=torch.long)
                step_drop = drop_extra
            else:
                mel_in = mel
                mel_in_len = torch.tensor([mel.shape[-1]], device=self._device, dtype=torch.long)
                step_drop = 0

            if pre_size > 0 and mel_in.shape[-1] >= pre_size:
                self._pre_cache_mel = mel_in[:, :, -pre_size:].clone()
            elif pre_size > 0:
                self._pre_cache_mel = mel_in.clone()

            (
                self._prev_pred,
                _texts,
                self._cache_last_channel,
                self._cache_last_time,
                self._cache_last_channel_len,
                self._prev_hyps,
            ) = model.conformer_stream_step(
                processed_signal=mel_in,
                processed_signal_length=mel_in_len,
                cache_last_channel=self._cache_last_channel,
                cache_last_time=self._cache_last_time,
                cache_last_channel_len=self._cache_last_channel_len,
                keep_all_outputs=is_final,
                previous_hypotheses=self._prev_hyps,
                previous_pred_out=self._prev_pred,
                drop_extra_pre_encoded=step_drop,
                return_transcription=True,
            )

        if self._prev_hyps and hasattr(self._prev_hyps[0], "text"):
            return strip_language_tag(str(self._prev_hyps[0].text))
        return self._last_text

    def feed(self, pcm_float32_16k: np.ndarray) -> str | None:
        if self._closed or pcm_float32_16k.size == 0:
            return None

        self._pending_audio = np.concatenate((self._pending_audio, pcm_float32_16k))
        emitted: str | None = None

        while self._pending_audio.size >= self._step_samples:
            block = self._pending_audio[: self._step_samples]
            self._pending_audio = self._pending_audio[self._step_samples :]
            text = self._process_audio_block(block, is_final=False)
            if text != self._last_text:
                self._last_text = text
                emitted = text

        return emitted

    def finish(self) -> str:
        if self._closed:
            return self._last_text

        # Complète le dernier bloc avec un court silence pour vider le contexte droit.
        tail = self._pending_audio
        self._pending_audio = np.empty(0, dtype=np.float32)
        pad_len = max(self._step_samples - tail.size, 1600)
        final_block = np.concatenate((tail, np.zeros(pad_len, dtype=np.float32)))
        self._last_text = self._process_audio_block(final_block, is_final=True)
        self.close()
        return self._last_text

    def close(self) -> None:
        self._closed = True
        self._pending_audio = np.empty(0, dtype=np.float32)
        self._pre_cache_mel = None
        self._cache_last_channel = None
        self._cache_last_time = None
        self._cache_last_channel_len = None
        self._prev_hyps = None
        self._prev_pred = None


class NemoSttEngine:
    """Moteur STT chargé en permanence sur GPU 0 (RTX 4090)."""

    def __init__(self, settings: SttSettings) -> None:
        self.settings = settings
        self.model: Any = None
        self.torch_mod: Any = None
        self.torch_dtype: Any = None
        self.lock = threading.Lock()
        self.chunk_frames: int = 56
        self.pre_encode_cache_size: int = 9
        self.drop_extra_pre_encoded: int = 2
        self._streaming_mode = "nemo_cache_aware"

    @property
    def loaded(self) -> bool:
        return self.model is not None

    @property
    def device(self) -> str:
        return self.settings.device

    @property
    def model_id(self) -> str:
        return self.settings.model_id

    @property
    def streaming_mode(self) -> str:
        return self._streaming_mode

    def load(self) -> None:
        if self.model is not None:
            return

        import torch
        from huggingface_hub import snapshot_download
        import nemo.collections.asr as nemo_asr

        self.torch_mod = torch
        if self.settings.device.startswith("cuda") and not torch.cuda.is_available():
            raise RuntimeError("CUDA est indisponible dans l'environnement STT.")

        local_dir = snapshot_download(
            repo_id=self.settings.model_id,
            revision=self.settings.model_revision,
            local_files_only=os.environ.get("HF_HUB_OFFLINE", "0") == "1",
        )
        nemo_files = list(Path(local_dir).glob("*.nemo"))
        if nemo_files:
            model = nemo_asr.models.ASRModel.restore_from(
                restore_path=str(nemo_files[0]),
                map_location=self.settings.device,
            )
        else:
            model = nemo_asr.models.ASRModel.from_pretrained(
                model_name=self.settings.model_id,
                map_location=self.settings.device,
            )

        self.torch_dtype = _resolve_torch_dtype(torch, self.settings.dtype)
        model = model.to(device=self.settings.device, dtype=self.torch_dtype)
        model.eval()

        # Configure le streaming cache-aware natif.
        att_ctx = _CHUNK_MS_TO_CONTEXT.get(self.settings.stream_chunk_ms, [56, 6])
        model.encoder.set_default_att_context_size(att_ctx)
        model.encoder.setup_streaming_params()
        scfg = model.encoder.streaming_cfg
        self.chunk_frames = scfg.chunk_size[1] if isinstance(scfg.chunk_size, (list, tuple)) else int(scfg.chunk_size)
        self.pre_encode_cache_size = (
            scfg.pre_encode_cache_size[1]
            if isinstance(scfg.pre_encode_cache_size, (list, tuple))
            else int(scfg.pre_encode_cache_size)
        )
        self.drop_extra_pre_encoded = int(scfg.drop_extra_pre_encoded)

        self.model = model

        # Chauffe les noyaux CUDA/Triton au démarrage pour éviter 9 s sur la 1re requête.
        warmup = _CacheAwareNemoStreamSession(self, language="auto")
        warmup.feed(np.zeros(self.chunk_frames * 160, dtype=np.float32))
        warmup.finish()
        logger.info(
            "Modèle STT chargé et chauffé sur %s (%s, att_context=%s).",
            self.settings.device,
            self.settings.dtype,
            att_ctx,
        )

    def _run_transcribe(self, audio_16k: np.ndarray, language: str) -> str:
        assert self.model is not None
        assert self.torch_mod is not None

        tmp_dir = os.environ.get("TMPDIR") or None
        with tempfile.NamedTemporaryFile(suffix=".wav", dir=tmp_dir, delete=True) as tmp:
            sf.write(tmp.name, audio_16k, TARGET_SAMPLE_RATE, subtype="PCM_16")
            with self.torch_mod.inference_mode():
                results = self.model.transcribe(
                    [tmp.name],
                    batch_size=1,
                    verbose=False,
                    target_lang=language,
                )

        if not results:
            return ""
        first = results[0]
        raw = first if isinstance(first, str) else getattr(first, "text", str(first))
        return strip_language_tag(str(raw))

    def _ensure_supported_language(self, language: str) -> None:
        if self.model is None:
            return
        try:
            self.model.resolve_prompt_language(language)
        except Exception as exc:
            raise AudioValidationError(
                422,
                f"Langue non prise en charge par le modèle : {language}",
            ) from exc

    def transcribe_wav(self, audio_16k: np.ndarray, language: str = "auto") -> str:
        if self.model is None:
            self.load()
        self._ensure_supported_language(language)
        with self.lock:
            return self._run_transcribe(audio_16k, language)

    def create_stream_session(self, language: str = "auto") -> StreamSessionProtocol:
        if self.model is None:
            self.load()
        self._ensure_supported_language(language)
        return _CacheAwareNemoStreamSession(self, language=language)
