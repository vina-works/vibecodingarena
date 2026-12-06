# API STT Streaming (Nemotron) et OCR (GLM-OCR) sur `omarchy`

Service HTTP et WebSocket hébergé sur la station `omarchy` (RTX 4090, 24 Go VRAM) et accessible via le reverse proxy public (ex. `https://api.sunshyne.cc`) ou sur le réseau Tailscale (`100.117.32.27:8010`).

## Architecture

Trois processus indépendants gérés par `systemd --user` avec trois environnements Python 3.12 isolés (`uv`) :

- `stt-ocr-gateway` (`100.117.32.27:8010`) : point d'entrée unique, garde ASGI (jeton court terme `HS256` ou `X-API-Key` optionnelle, taille réelle des requêtes y compris en transfert par morceaux, file d'attente `MAX_PENDING`, rejet des secrets dans l'URL).
- `stt-api` (`127.0.0.1:8011`) : `nvidia/nemotron-3.5-asr-streaming-0.6b` chargé en permanence sur GPU 0 (`bfloat16`), expose `POST /stt` et `WS /stt/stream`.
- `ocr-api` (`127.0.0.1:8012`) : `zai-org/GLM-OCR` chargé en permanence sur GPU 0 (`bfloat16`, `OCR_MAX_NEW_TOKENS=4096`), expose `POST /ocr`.

Les deux modèles restent en VRAM en permanence (~4 Go sur 24 Go) et ne se bloquent jamais mutuellement.

## Contrat de l'API

| Route | Auth | Entrée | Sortie |
|---|---|---|---|
| `GET /health` | Aucune | - | `{"status": "ok"\|"degraded", "stt": {...}, "ocr": {...}}` |
| `POST /stt` | `Authorization: Bearer <jeton>` (scope `stt`) ou `X-API-Key` | Multipart `file` (WAV), `language` optionnel (`auto`, `fr-FR`...) | `{"text": "..."}` |
| `WS /stt/stream` | 1er message JSON `{"type":"auth","token":"..."}` (scope `stt`), `Authorization: Bearer` ou `X-API-Key` | `{"type":"start","language":"fr-FR","sample_rate":16000,"encoding":"pcm_s16le"}` puis trames binaires PCM s16le 16 kHz mono, puis `{"type":"end"}` | `{"type":"ready",...}`, `{"type":"partial","text":"...","seq":N}`, `{"type":"final","text":"..."}` |
| `POST /ocr` | `Authorization: Bearer <jeton>` (scope `ocr`) ou `X-API-Key` | Multipart `file` (image PNG/JPEG/WEBP) | `{"text": "..."}` |

Les jetons court terme (90 s, usage unique via `jti`, audience `stt-ocr-api`, signés avec `MEDIA_TOKEN_SECRET`) sont délivrés par l'Edge Function Supabase `media-token` après vérification de la session utilisateur. Aucune clé secrète n'est embarquée dans les apps Flutter.

Codes HTTP : `401` jeton ou clé absent, expiré, réutilisé, mauvais scope ou passé dans l'URL ; `413` corps > 20 Mio, audio > 300 s ou image > 25 MP ; `415` format illisible ; `422` `language` invalide ; `503` service saturé (`Retry-After: 5`).

## Exploitation sur `omarchy`

```bash
systemctl --user status stt-api ocr-api stt-ocr-gateway
systemctl --user restart stt-api ocr-api stt-ocr-gateway
journalctl --user -u stt-api -f
curl -s http://100.117.32.27:8010/health
```

Variables de `stt-ocr-gateway` dans `~/.config/stt-ocr-api/api.env` (mode `600`, au moins une des deux clés requise) :

- `MEDIA_TOKEN_SECRET` : secret ASCII (>= 32 caractères) partagé avec l'Edge Function `media-token` sur `tenkko`.
- `CORS_ALLOW_ORIGINS` : origines autorisées séparées par des virgules (ex. `https://famille.tenkko.fr,https://aine.tenkko.fr,https://partenaire.tenkko.fr`).
- `API_KEY` : facultative, réservée aux appels serveur ou administration.

Ne colle jamais ces secrets dans un commit, un ticket ou un log.

## Tests automatiques

```bash
cd ~/stt-ocr-api
PYTHONPATH=. ./venv-gateway/bin/pytest -v tests/
```
