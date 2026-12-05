# stt-ocr-api

Sources de l'API HTTP locale de transcription (STT) et de reconnaissance de texte (OCR) installée sur le serveur tenkko.

Toute la documentation (architecture, exploitation, versions figées, pièges, suite à donner) est dans [`docs/stt-ocr-api.md`](../../docs/stt-ocr-api.md).

Ce dossier n'est pas un package Flutter : il n'est pas dans le workspace pub et `dart run tool/check.dart` ne le vérifie pas.

## Contenu

- `app/` : l'API (FastAPI). `guard.py` contrôle la clé et la taille, `models.py` charge un modèle à la fois.
- `tests/` : tests de la garde et des routes, avec de faux modèles. Depuis ce dossier : `pip install -r requirements.in httpx`, puis `python -m unittest discover -s tests`.
- `install-service.sh` : installation root sur tenkko (utilisateur, venv, modèles, clé API, unité systemd). Lance-le avec `sudo bash install-service.sh`. Il génère la clé et ne l'affiche qu'une fois.
- `stt-ocr-api.service` : l'unité systemd.
- `requirements-torch.txt`, `requirements.in`, `requirements.lock` : dépendances figées.
- `download_models.py` : télécharge les modèles aux révisions figées.
- `samples/` : un WAV et une image pour le test de bout en bout.
