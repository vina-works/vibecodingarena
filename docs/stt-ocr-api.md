# API STT et OCR sur tenkko : passation

Ce document permet de reprendre le chantier sans avoir suivi son installation. Il dit ce qui tourne, où, pourquoi c'est fait ainsi, comment l'exploiter et ce qui reste à faire.

État au 5 décembre 2026 : l'API est installée et le service est actif. Ses sources sont dans `tools/stt-ocr-api/` de ce dépôt ; la copie qui tourne est dans `/opt/stt-ocr-api` sur tenkko.

## En bref

Une API HTTP locale, sur le serveur tenkko (Scaleway Dedibox, CPU seul), avec deux routes :

- `POST /stt` : un fichier WAV, retourne `{"text": "..."}`. Modèle : `nvidia/nemotron-3.5-asr-streaming-0.6b`.
- `POST /ocr` : une image, retourne `{"text": "..."}`. Modèle : `zai-org/GLM-OCR`.

Elle écoute sur `127.0.0.1:8010` seulement. Rien n'est exposé : ni port de pare-feu, ni route Caddy. Toutes les routes exigent l'en-tête `X-API-Key`, sauf `/health`.

## Contraintes qui expliquent les choix

Le serveur a 4 coeurs AMD EPYC (avx2, sans instructions bf16), 7,7 Go de RAM et pas de swap. Il héberge déjà Supabase, Vaultwarden, Caddy et d'autres conteneurs : ils utilisent environ 2 Go, il reste 5,7 Go. Un dépassement mémoire du service ne doit jamais toucher la production.

| Choix | Raison |
|---|---|
| transformers au lieu de NeMo | NeMo 3.0.0 dépasse 4,5 Go de RAM au chargement du `.nemo` (tué par le plafond). Le même modèle via transformers monte à 3 Go. |
| Un seul modèle chargé à la fois | Les deux ensemble demandent environ 4,5 Go de poids, plus les calculs. |
| OCR en bfloat16 | float32 est trois fois plus rapide (12 s contre 36 s) mais monte à 5,1 Go. |
| `TMPDIR` sur disque | `/tmp` est un tmpfs : un fichier de 2,4 Go y consomme 2,4 Go de RAM. |
| Port 8010 | Le port 8000 est pris par un autre service de tenkko. |
| `MemoryMax=3500M`, `MemorySwapMax=0` | Seul ce service est tué en cas de dépassement. Pas de `MemoryHigh` : le pic mesuré (3,36 Go) le dépasserait et le service serait freiné. |
| `Nice=10`, `CPUWeight=20`, `IOWeight=20` | Une inférence de plusieurs dizaines de secondes ne doit pas ralentir Postgres et Supabase, qui partagent les 4 coeurs. Non mesuré. |

NeMo 3.0.0 et transformers 5.26.0 s'installent ensemble sans conflit. Mais NeMo 3.0.0 (commit `fd6a877539710e2b98f28c43272ff81312f83417`) ne contient pas le support du prompt de langue de ce modèle (PR #15940 du 23 octobre 2026). Revenir à NeMo demande de figer un commit de `main` (tête observée le 5 décembre 2026 : `e0d1eac9c72e5b36b4cd3e5ca2c807dbd01762b0`) et plus de RAM.

## Ce qui est installé sur tenkko

| Élément | Emplacement |
|---|---|
| Code, environnement, poids | `/opt/stt-ocr-api` (propriétaire `stt-ocr`, mode 750) |
| Unité systemd | `/etc/systemd/system/stt-ocr-api.service` |
| Clé API | `/etc/stt-ocr-api.env` (root, mode 600), ligne `API_KEY=...` |
| Utilisateur de service | `stt-ocr` (système, sans shell) |
| Fichiers reçus (temporaires) | `/opt/stt-ocr-api/tmp` |
| Poids des modèles | `/opt/stt-ocr-api/hf` (chargés hors ligne) |

L'accès à `/opt/stt-ocr-api` demande `sudo`. La clé n'est dans aucun fichier du dépôt, ni dans l'unité systemd.

## Exploitation

```bash
sudo systemctl status stt-ocr-api
sudo systemctl restart stt-ocr-api
sudo journalctl -u stt-ocr-api -f
curl -s http://127.0.0.1:8010/health
```

`/health` retourne `{"status":"ok","loaded":null}`. `loaded` vaut `asr`, `ocr` ou `null` (aucun modèle en mémoire).

Appel de test, depuis tenkko :

```bash
KEY=$(sudo sed -n 's/^API_KEY=//p' /etc/stt-ocr-api.env)
# L'en-tête passe par un fichier : la clé n'apparaît pas dans la liste des processus.
curl -H @<(printf 'X-API-Key: %s
' "$KEY") -F file=@/opt/stt-ocr-api/samples/test.wav http://127.0.0.1:8010/stt
curl -H @<(printf 'X-API-Key: %s
' "$KEY") -F file=@/opt/stt-ocr-api/samples/test.png http://127.0.0.1:8010/ocr
```

Résultats attendus : une phrase anglaise sur la météo de Barcelone, puis `Facture 2026-1042\nTotal: 123,45 EUR`. Dans les deux cas, ne colle jamais la clé dans un ticket, un chat ou un log.

Pour changer la clé :

```bash
sudo sh -c 'umask 077; printf "API_KEY=%s\n" "$(head -c 48 /dev/urandom | base64 -w0 | tr -d "=+/" | head -c 48)" > /etc/stt-ocr-api.env'
sudo systemctl restart stt-ocr-api
```

Relis ensuite la nouvelle clé avec la commande `sed` ci-dessus et mets-la dans le gestionnaire de mots de passe. Prévois les applications qui utilisent l'ancienne.

Pour appeler l'API depuis une autre machine, ne l'ouvre pas directement. Il faut une décision : un tunnel SSH, ou une route Caddy avec TLS. Demande l'accord de Terence avant d'ouvrir un port ou une route.

## Contrat de l'API

| Route | Entrée | Sortie |
|---|---|---|
| `POST /stt` | formulaire multipart : `file` (WAV), `language` optionnel (`auto` par défaut, `fr-FR`, `en-US`...) | `{"text": "..."}` |
| `POST /ocr` | formulaire multipart : `file` (image) | `{"text": "..."}` |
| `GET /health` | aucune clé | `{"status": "ok", "loaded": ...}` |

| Code | Cas |
|---|---|
| 401 | clé absente ou fausse |
| 413 | corps de plus de 20 Mio, audio de plus de 300 s, image de plus de 12 millions de pixels |
| 415 | fichier illisible, ou audio qui n'est pas un WAV |
| 422 | `language` invalide ou refusée par le modèle |
| 503 | plus de 3 requêtes en attente (en-tête `Retry-After: 30`), ou plus de 16 connexions simultanées (réponse d'uvicorn, sans `Retry-After`) |
| 500 | erreur inattendue du modèle ou du décodage : voir `journalctl -u stt-ocr-api` |

L'ordre de grandeur des durées (mesuré sur tenkko) : `/stt` 5 s pour 11 s d'audio si le modèle est chargé, environ 20 s à froid ; `/ocr` environ 36 s pour une petite image, et plus pour une page dense. Prévois un long délai d'attente côté client.

## Architecture du code

Quatre fichiers dans `app/` (dossier `/opt/stt-ocr-api/app`) :

- `config.py` : réglages lus dans l'environnement, et les révisions figées des modèles. Le service refuse de démarrer si `API_KEY` fait moins de 32 caractères.
- `guard.py` : une garde ASGI placée avant FastAPI. Elle vérifie la clé avec `secrets.compare_digest` sur des octets, avant de lire le corps. Elle compte les octets réellement reçus (le `Content-Length` d'un client ne suffit pas) et remplace par un 413 l'erreur 400 que FastAPI produit sur un corps tronqué.
- `models.py` : le gestionnaire de modèles. Un verrou garantit une inférence à la fois. Charger un modèle décharge l'autre et rend la mémoire au système (`gc` puis `malloc_trim`). Un observateur décharge le modèle après 300 s d'inactivité. Le verrou reste pris tant que le thread d'inférence tourne, même si le client abandonne : un thread ne s'interrompt pas, et un second modèle chargé en parallèle dépasserait le plafond de mémoire.
- `main.py` : les routes. Avant la file d'attente, seul l'en-tête du fichier est vérifié (format, durée, fréquence, pixels), en mémoire constante, donc un fichier refusé sur son en-tête ne déclenche aucun chargement de modèle. Un fichier dont l'en-tête est valide mais dont le corps est corrompu (PNG tronqué, WAV abîmé) n'est détecté qu'au décodage : le modèle est alors déjà chargé avant le refus en 415. Le décodage lourd (WAV mono 16 kHz avec `soundfile` et `scipy`, image RGB avec `Pillow` et orientation EXIF) se fait ensuite dans le thread de travail, sous le verrou, pour ne jamais s'ajouter à une inférence en cours. Les fréquences qui demanderaient un filtre de ré-échantillonnage géant sont refusées (415).

Réglages par variables d'environnement (valeurs par défaut) : `MAX_UPLOAD_BYTES` (20 Mio), `MAX_AUDIO_SECONDS` (300), `MAX_IMAGE_PIXELS` (12 000 000), `OCR_MAX_NEW_TOKENS` (1024), `OCR_MAX_SECONDS` (240), `OCR_DTYPE` (`bfloat16`), `MAX_PENDING` (3), `IDLE_UNLOAD_SECONDS` (300). Pour les changer, ajoute des lignes `Environment=` à l'unité, puis `sudo systemctl daemon-reload && sudo systemctl restart stt-ocr-api`.

## Versions figées

| Élément | Version |
|---|---|
| Modèle ASR | `ea30d66debe3740a08b573244286791d423d6b3e` |
| Modèle OCR | `2e85a62840ccac27daa451df36c736c4636b8628` |
| transformers | 5.26.0 (release PyPI, tag `v5.26.0`) |
| torch et torchvision | 2.15.0+cpu et 0.29.2+cpu (index `https://download.pytorch.org/whl/cpu`) |
| Python | 3.12 (installé par uv dans `/opt/stt-ocr-api/python`) |
| uv | 0.13.13, sha256 `f5721ccf97321af0b405ca7d615a830a332848e3dfb293bcd93e95c829ab37a9` |

Versions minimales de transformers : GLM-OCR dès la 5.1.0 (commit `3fa4da70f5d1da3ab1a8304bd2339eab7004b157`), Nemotron 3.5 ASR dès la 5.13.0 (commit `d9055545a3a17df7ba8682e36d88c9bf4122c7c6`). Seule la 5.26.0 est testée.

Les autres dépendances sont dans `/opt/stt-ocr-api/requirements.lock` (gel complet). Un venv neuf installé depuis ce fichier a donné exactement le même gel.

## Ce qui est vérifié, et ce qui ne l'est pas

Vérifié sur tenkko :

- Sans clé, avec une mauvaise clé ou avec une clé non ASCII : 401.
- 25 Mio : 413, en envoi normal et en transfert par morceaux.
- Un MP3 envoyé à `/stt`, un WAV envoyé à `/ocr` : 415.
- `/stt` et `/ocr` donnent le bon texte sur les fichiers de `samples/`.
- Pic mémoire du service : 3,36 Go, sous le plafond de 3,5 Go. La mémoire plate de l'ASR a été mesurée de 11 à 66 s d'audio.
- Le service tourne avec `ProtectSystem=strict`, `PrivateTmp` et `NoNewPrivileges`.

Non vérifié :

- Les options de durcissement `PrivateDevices`, `ProtectKernel*`, `LockPersonality`, `RestrictSUIDSGID` : impossible à tester sans root. Le script d'installation les a posées et le service a démarré, ce qui laisse penser qu'elles passent.
- Les 300 s d'audio : on n'a pas dépassé 66 s.
- La marge mémoire avec un décodage lourd (photo de 12 millions de pixels, WAV de 20 Mio) pendant qu'un modèle est chargé : le plafond est de 3,5 Go pour un pic mesuré de 3,36 Go, sans ces cas. Mesure-la avant d'augmenter les limites.
- La latence de Supabase pendant un `/ocr`, avec `Nice` et `CPUWeight`.
- Les corrections de la revue (décodage sous le verrou, limite de durée de l'OCR, verrou conservé quand le client abandonne) sont testées avec de faux modèles, pas sur tenkko avec les vrais. Tant que `install-service.sh` n'est pas relancé, le service installé garde l'ancienne version.
- Une image de plusieurs mégapixels ou une page dense : on n'a testé qu'une image de 900 sur 260 pixels.
- La qualité sur du français : les tests sont en anglais.
- Les versions minimales de transformers.
- Les tests automatiques n'utilisent que de faux modèles (voir « Premier travail à faire »).
- Un texte d'OCR coupé par `OCR_MAX_NEW_TOKENS` ou `OCR_MAX_SECONDS` revient en 200 avec `"truncated": true`, jamais en erreur.

## Pièges rencontrés

- `pkill -f motif` lancé depuis une commande SSH se tue lui-même (le motif est dans sa propre ligne de commande). Écris le motif avec des crochets : `pkill -f "[u]vicorn app.main"`.
- Un `systemd-run --user` ne peut pas appliquer les options de durcissement qui demandent des capacités. Il sert à tester la mémoire (`-p MemoryMax=...`), pas le sandbox complet.
- Charger le `.nemo` décompresse 2,4 Go dans `$TMPDIR`. Si `TMPDIR` pointe sur `/tmp`, la RAM disponible tombe à quelques centaines de Mo. Après un échec, vérifie `/tmp` et supprime les dossiers `tmp*` que tu y trouves.
- Hugging Face limite les téléchargements sans jeton. C'est suffisant ici, les poids sont déjà en place.

## Premier travail à faire

1. **Brancher les tests en CI.** `tools/stt-ocr-api/tests/` teste la garde (clé, 413 en transfert par morceaux), la lecture du WAV et de l'image et le gestionnaire de modèles, avec de faux modèles. Depuis `tools/stt-ocr-api` : `pip install -r requirements.in httpx`, puis `python -m unittest discover -s tests`. Sans les dépendances, les tests des routes sont ignorés. Aucun job ne les lance : `.github/` est protégé, c'est une décision de Terence.
2. **Comparer le dépôt et tenkko.** Le dossier du dépôt est la source de vérité ; `/opt/stt-ocr-api` est une copie installée. Après une modification, relance `install-service.sh` (il recopie le code) puis `sudo systemctl restart stt-ocr-api`.
3. **Tester sur du français** : un WAV français, une facture scannée, une page dense. Mesurer les durées et la mémoire.
4. **Décider de l'exposition.** Qui appelle l'API, et depuis où ? Tunnel SSH, route Caddy avec TLS, ou appel local seulement. À trancher avec Terence.

## Pistes d'amélioration

- OCR plus rapide sans dépasser la RAM : quantification int8 des poids, ou plus de RAM ou un swap sur le serveur (demande sudo et une décision sur l'hébergement). Avec 2 Go de RAM de plus, float32 est possible.
- Si la RAM augmente : garder les deux modèles chargés, supprimer le déchargement, remonter `MemoryMax`.
- Retour au chemin NeMo : voir « Contraintes ». Il apporte le streaming natif du modèle, mais demande de figer un commit de `main`.
- Longs audios : découper en morceaux de 30 s au lieu de refuser au-delà de 300 s.
- Supervision : un contrôle de `/health` et un suivi de la mémoire du service.
- Rotation de la clé : un petit script qui la change et l'affiche une seule fois.

## Références

- Fiches des modèles : `https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b` et `https://huggingface.co/zai-org/GLM-OCR`.
- Licences : Nemotron 3.5 ASR sous OpenMDW-1.1, GLM-OCR sous MIT.
- Autres documents du dépôt : `docs/deploiement.md` (Supabase auto-hébergé et image Docker sur tenkko).
