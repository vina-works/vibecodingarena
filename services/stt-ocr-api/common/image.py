"""Validation et décodage d'images pour le service OCR."""

from __future__ import annotations

import io

from PIL import Image, UnidentifiedImageError


class ImageValidationError(Exception):
    """Erreur de validation image avec code HTTP associé."""

    def __init__(self, status_code: int, message: str) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.message = message


def decode_and_validate_image(raw_bytes: bytes, max_pixels: int = 25_000_000) -> Image.Image:
    """Vérifie le format et la taille en pixels avant de décoder l'image en RGB."""
    if not raw_bytes:
        raise ImageValidationError(415, "Le fichier image est vide.")

    # Désactive la limite globale de Pillow pour appliquer notre seuil exact en 413.
    previous_limit = Image.MAX_IMAGE_PIXELS
    Image.MAX_IMAGE_PIXELS = None
    try:
        try:
            with Image.open(io.BytesIO(raw_bytes)) as probe:
                width, height = probe.size
                if width <= 0 or height <= 0:
                    raise ImageValidationError(415, "Image invalide.")
                if width * height > max_pixels:
                    raise ImageValidationError(
                        413,
                        f"L'image dépasse la limite autorisée ({max_pixels} pixels).",
                    )
                probe.load()
                return probe.convert("RGB")
        except ImageValidationError:
            raise
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            raise ImageValidationError(415, "Le fichier envoyé n'est pas une image lisible.") from exc
    finally:
        Image.MAX_IMAGE_PIXELS = previous_limit
