"""Configuration lue dans l'environnement. Aucune valeur secrète en dur."""
import os

ASR_MODEL_ID = "nvidia/nemotron-3.5-asr-streaming-0.6b"
ASR_REVISION = "ea30d66debe3740a08b573244286791d423d6b3e"
OCR_MODEL_ID = "zai-org/GLM-OCR"
OCR_REVISION = "2e85a62840ccac27daa451df36c736c4636b8628"


def _int(name: str, default: int) -> int:
    return int(os.environ.get(name, default))


def load_api_key() -> bytes:
    key = os.environ.get("API_KEY", "")
    if len(key) < 32:
        raise RuntimeError("API_KEY absente ou trop courte (32 caracteres minimum).")
    return key.encode("utf-8")


# Taille maximale du corps de la requete, en octets (20 Mio).
MAX_UPLOAD_BYTES = _int("MAX_UPLOAD_BYTES", 20 * 1024 * 1024)
# Duree audio maximale acceptee, en secondes.
MAX_AUDIO_SECONDS = _int("MAX_AUDIO_SECONDS", 300)
# Nombre maximal de pixels d'une image acceptee.
MAX_IMAGE_PIXELS = _int("MAX_IMAGE_PIXELS", 12_000_000)
# Nombre maximal de jetons generes par l'OCR.
OCR_MAX_NEW_TOKENS = _int("OCR_MAX_NEW_TOKENS", 1024)
# Duree maximale de generation de l'OCR, en secondes (texte coupe au-dela).
OCR_MAX_SECONDS = _int("OCR_MAX_SECONDS", 240)
# bfloat16 ou float32.
OCR_DTYPE = os.environ.get("OCR_DTYPE", "bfloat16")
# Requetes en attente (en plus de celle en cours) avant de repondre 503.
MAX_PENDING = _int("MAX_PENDING", 3)
# Decharge le modele de la RAM apres ce delai sans requete (0 = jamais).
IDLE_UNLOAD_SECONDS = _int("IDLE_UNLOAD_SECONDS", 300)
