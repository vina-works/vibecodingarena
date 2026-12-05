# Guide d'intégration STT (Nemotron Streaming)

Ce document s'adresse aux développeurs qui intègrent la dictée vocale dans les apps Flutter du dépôt `vibecodingarena`. Il décrit comment accéder au serveur STT de développement (`omarchy`), le contrat exact de l'API (streaming WebSocket et mode fichier) et l'emplacement précis où implémenter la fonctionnalité dans le monorepo.

---

## 1. Accès au serveur STT de développement (`omarchy`)

Le serveur tourne sur la station `omarchy` (RTX 4090, 24 Go VRAM) avec le modèle `nvidia/nemotron-3.5-asr-streaming-0.6b` chargé en permanence en `bfloat16` (streaming natif cache-aware NeMo, premier partiel autour de 50 ms, ~12 ms par bloc de 560 ms).

- **Adresse Tailscale** : `http://100.117.32.27:8010` (WebSocket : `ws://100.117.32.27:8010/stt/stream`)
- **Authentification** : en-tête `X-API-Key: <API_KEY>` (ou premier message JSON en WebSocket, voir section 2). La clé est transmise hors Git (gestionnaire de mots de passe ou canal privé). Ne la commite jamais et ne la loggue jamais.

### Obtenir l'accès réseau (via Tailscale)

Le port `8010` écoute uniquement sur l'interface Tailscale (`100.117.32.27`), pas sur Internet.

1. Installe Tailscale sur ta machine et connecte-toi avec ton compte.
2. Demande au propriétaire d'`omarchy` un lien de partage du nœud (`Tailscale Admin -> Machines -> omarchy -> Share`).
3. Accepte l'invitation, puis vérifie la connexion sans clé :

```bash
curl -s http://100.117.32.27:8010/health
```

Réponse attendue (HTTP 200) :

```json
{
  "status": "ok",
  "stt": {
    "status": "ok",
    "model": "nvidia/nemotron-3.5-asr-streaming-0.6b",
    "device": "cuda:0",
    "loaded": true,
    "streaming": true,
    "streaming_mode": "nemo_cache_aware",
    "active_streams": 0
  },
  "ocr": {
    "status": "ok",
    "model": "zai-org/GLM-OCR",
    "device": "cuda:0",
    "loaded": true
  }
}
```

---

## 2. Contrat de l'API STT

### A. Streaming temps réel : `WS /stt/stream` (recommandé)

C'est le chemin à privilégier pour afficher le texte mot par mot pendant que l'utilisateur parle.

#### 1) Authentification

Deux méthodes sont acceptées (ne passe jamais la clé dans l'URL, la passerelle ferme avec le code `4401`) :

- **Mobile / Desktop (en-tête HTTP à la connexion)** : `X-API-Key: <API_KEY>`.
- **Flutter Web (premier message texte JSON, dans les 5 secondes)** : les navigateurs ne permettent pas d'en-têtes personnalisés sur `WebSocket`. Envoie d'abord :

```json
{"type": "auth", "api_key": "<API_KEY>"}
```

Le serveur répond :

```json
{"type": "auth_ok"}
```

#### 2) Démarrage de la session

Envoie un message texte JSON :

```json
{
  "type": "start",
  "language": "fr-FR",
  "sample_rate": 16000,
  "encoding": "pcm_s16le"
}
```

Valeurs acceptées pour `language` : `"fr-FR"`, `"fr"`, `"en-US"`, `"auto"`, etc. (les 32 locales prises en charge par Nemotron 3.5 ASR). Pour la dictée de l'application, utilise `"fr-FR"` par défaut.

Le serveur répond :

```json
{"type": "ready", "language": "fr-FR"}
```

#### 3) Envoi de l'audio et réception des partiels

- Envoie des **trames binaires** contenant de l'audio brut **PCM 16 bits signés little-endian (`pcm_s16le`), mono, 16 000 Hz**.
- Taille conseillée par trame : 160 ms à 560 ms (par exemple 320 ms = 10 240 octets, ou 560 ms = 17 920 octets).
- Dès que le texte évolue, le serveur renvoie une trame texte JSON :

```json
{"type": "partial", "text": "Rendez-vous chez le médecin mardi", "seq": 4}
```

Note : chaque `partial` contient la **transcription cumulée depuis le début de la dictée** (pas seulement le dernier mot). Remplace simplement le texte affiché par `msg["text"]`.

#### 4) Fin de dictée

Envoie :

```json
{"type": "end"}
```

Le serveur vide le tampon final et renvoie :

```json
{"type": "final", "text": "Rendez-vous chez le médecin mardi matin à dix heures."}
```

Puis ferme la connexion WebSocket.

#### 5) Limites et erreurs WebSocket

- Durée maximale d'une session : `300 s`.
- Timeout d'inactivité : `30 s` sans trame audio.
- Sessions simultanées maximales : `4`.
- Format d'erreur serveur : `{"type": "error", "code": "...", "message": "..."}` (le champ `message` est déjà une phrase en français affichable). Codes possibles : `busy` (fermeture `1013`), `idle_timeout`, `audio_too_long`, `invalid_config`, `invalid_pcm`, `upstream_unavailable`.

### B. Mode fichier WAV (repli) : `POST /stt`

Utile si un appareil ne peut pas streamer le micro en direct.

```bash
curl -s \
  -H "X-API-Key: <API_KEY>" \
  -F "file=@audio.wav" \
  -F "language=fr-FR" \
  http://100.117.32.27:8010/stt
```

Réponse (HTTP 200) : `{"text": "..."}`.

Codes d'erreur HTTP :
- `401` : clé absente, fausse ou non-ASCII.
- `413` : corps > 20 Mio ou audio > 300 s.
- `415` : fichier qui n'est pas un WAV lisible.
- `422` : `language` invalide ou non pris en charge par le modèle.
- `503` : trop de requêtes en attente (en-tête `Retry-After: 5`).

---

## 3. Où implémenter la fonctionnalité dans le monorepo

**Règle centrale : tout le code STT vit dans `packages/dictation/` (`vca_dictation`), jamais dans `apps/mobile`, `apps/aine` ou `apps/web`.**

Ainsi, toutes les apps (mobile Famille, mobile Aîné, app Web) bénéficient automatiquement de la même dictée en streaming sans dupliquer le code. L'app mobile branche déjà `DictationFeature` dans `apps/mobile/lib/shell.dart`.

Respecte strictement les règles d'architecture du dépôt (`AGENTS.md`, vérifiées par `apps/mobile/test/architecture_test.dart`) :
- Sens des dépendances : `presentation -> domain <- data`.
- `domain/` reste en **Dart pur** (aucun import Flutter, HTTP, WebSocket ou micro).
- `data/` implémente les contrats du `domain/` (WebSocket, HTTP, micro), sans widget Flutter.
- `presentation/` passe uniquement par les use cases câblés dans `composition.dart`.
- Toutes les erreurs attendues retournent `Result.err(AppError(...))` avec une phrase en français, sans lever d'exception.

### Carte des fichiers à modifier ou créer dans `packages/dictation/`

| Couche | Fichier | Rôle |
|---|---|---|
| **Domain (contrats)** | `lib/src/domain/repositories/transcriber.dart` | Faire évoluer `Transcriber` (ou ajouter un contrat streaming) pour ouvrir une session qui consomme un `Stream<Uint8List>` de PCM 16 kHz mono et émet les partiels puis le texte final. |
| **Domain (contrats)** | `lib/src/domain/repositories/audio_recorder.dart` | Exposer un flux audio temps réel `Stream<Uint8List>` (PCM s16le 16 kHz mono) en plus de `start()` / `stop()`. |
| **Domain (use case)** | `lib/src/domain/usecases/dictate_and_extract.dart` | Conserver la validation (`careRecipientId`, texte vide, `maxDictationLength = 4000`) et l'appel final à `extractor.extract(...)` sur le texte transcrit. |
| **Data (réseau)** | `lib/src/data/repositories/ws_transcriber.dart` *(à créer)* | Implémentation WebSocket vers `WS /stt/stream` : gère l'auth (`X-API-Key` ou message `auth` sur web), `start`, envoi des trames binaires, réception `partial`/`final`, `end`, et mapping des erreurs en `AppError`. |
| **Data (micro)** | `lib/src/data/repositories/pcm_audio_recorder.dart` *(à créer)* | Capture du micro en PCM 16 bits 16 kHz mono (compatible mobile et web) avec gestion claire du refus de permission micro. |
| **Présentation** | `lib/src/presentation/dictation_controller.dart` | Ajouter `String liveTranscript = ''` mis à jour à chaque `partial` pendant `DictationStep.recording`, puis déclencher l'extraction sur le texte `final`. |
| **Présentation** | `lib/src/presentation/dictation_page.dart` | Afficher `liveTranscript` en direct pendant l'enregistrement (texte qui se remplit en temps réel). |
| **Composition** | `lib/src/composition.dart` | Remplacer `_UnavailableTranscriber` et `_UnavailableRecorder` par les implémentations réelles, en injectant l'URL et la clé depuis la configuration (`--dart-define`). Si la config STT est absente, garder le repli propre `_UnavailableTranscriber`. |
| **Tests** | `test/` | Écrire d'abord les tests unitaires et widgets avec de faux `Transcriber` / `AudioRecorder` (aucun appel réseau dans les tests) : réception de plusieurs `partial`, texte `final`, erreur `busy` / timeout / permission micro, annulation en cours de dictée. |

### Configuration au lancement (`--dart-define`)

Ne mets jamais l'URL privée ni la clé API en dur dans le code Dart. Passe-les au lancement en développement :

```bash
cd apps/mobile
flutter run -d chrome --web-port 3000 \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54421 \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<cle_locale> \
  --dart-define=STT_API_URL=http://100.117.32.27:8010 \
  --dart-define=STT_API_KEY=<API_KEY>
```

Note sécurité pour la mise en production ultérieure : la clé `STT_API_KEY` ne devra pas être embarquée dans les builds publics Flutter. L'étape d'exposition commune passera par un jeton court terme émis par Supabase (ou un proxy authentifié par JWT Supabase).

### Point produit à noter

Dans `docs/glossary.md`, la définition actuelle de **Dictée** mentionne que « l'audio ne le quitte jamais » (transcription locale). Comme la transcription passe désormais par notre serveur auto-hébergé, cette ligne du glossaire devra être mise à jour dans la PR après validation produit.

---

## 4. Checklist avant d'ouvrir la PR

1. `cd packages/dictation && flutter test` est vert (avec des tests couvrant les `partial`, le `final` et les erreurs).
2. `cd apps/mobile && flutter test test/architecture_test.dart` est vert (aucune violation de couches).
3. `dart run tool/check.dart` est lancé à la racine.
4. Aucune clé API, aucune adresse IP privée en dur, et aucun log du texte dicté dans le diff.
