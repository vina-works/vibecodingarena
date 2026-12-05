"""Telecharge les poids aux revisions figees. A lancer une fois, avec acces reseau.

Ensuite le service tourne avec HF_HUB_OFFLINE=1 et ne telecharge jamais rien.
"""
from huggingface_hub import snapshot_download

from app import config

print(snapshot_download(
    config.ASR_MODEL_ID,
    revision=config.ASR_REVISION,
    # Le fichier .nemo (2,4 Go) ne sert pas : on charge via transformers.
    allow_patterns=["*.json", "*.safetensors", "*.jinja"],
))
print(snapshot_download(config.OCR_MODEL_ID, revision=config.OCR_REVISION))
