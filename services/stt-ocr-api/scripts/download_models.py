"""Télécharge les poids figés de Nemotron 3.5 ASR et GLM-OCR dans HF_HOME."""

from __future__ import annotations

import os
import sys

from huggingface_hub import snapshot_download

from common.config import (
    DEFAULT_OCR_MODEL_ID,
    DEFAULT_OCR_MODEL_REVISION,
    DEFAULT_STT_MODEL_ID,
    DEFAULT_STT_MODEL_REVISION,
)


def main() -> int:
    hf_home = os.environ.get("HF_HOME")
    if not hf_home:
        print("HF_HOME doit être défini avant de lancer le téléchargement.", file=sys.stderr)
        return 1

    targets = [
        (
            "STT",
            os.environ.get("STT_MODEL_ID", DEFAULT_STT_MODEL_ID),
            os.environ.get("STT_MODEL_REVISION", DEFAULT_STT_MODEL_REVISION),
        ),
        (
            "OCR",
            os.environ.get("OCR_MODEL_ID", DEFAULT_OCR_MODEL_ID),
            os.environ.get("OCR_MODEL_REVISION", DEFAULT_OCR_MODEL_REVISION),
        ),
    ]

    for label, repo_id, revision in targets:
        print(f"[{label}] Téléchargement de {repo_id} @ {revision}...")
        path = snapshot_download(repo_id=repo_id, revision=revision)
        print(f"[{label}] OK -> {path}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
