# Vibe Coding Arena

Application Flutter avec Supabase auto-hébergé sur tenkko. Architecture et conventions : `AGENTS.md`.

## Structure

- `apps/` : les front ends Flutter. Aujourd'hui `apps/mobile` (première app mobile). Une app web et une seconde app mobile viendront à côté.
- `packages/` : le code partagé. `shared` (noyau) et une feature par package (`auth`).
- `supabase/` : le backend (migrations, RLS, tests, modèles d'e-mail).
- `docs/design/` : design system Simone et planches de maquettes UI ([guide d'entrée](docs/design/README.md)).

Détail et règles : `AGENTS.md`.

## Démarrer en local

Prérequis : Flutter et Docker Desktop.

```
npx supabase start
flutter pub get
cd apps/mobile
flutter run -d chrome --web-port 3000   --dart-define=SUPABASE_URL=http://127.0.0.1:54421   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH
```

Dans un émulateur Android, l'hôte s'appelle `10.0.2.2` : utilise `--dart-define=SUPABASE_URL=http://10.0.2.2:54421` et `flutter run -d <id de l'émulateur>`.

La clé ci-dessus est la clé publique par défaut de la pile locale, sans valeur hors de ta machine. Si elle change, `npx supabase status` affiche la bonne.

Ports locaux : API 54421, base 54422, Studio 54423, boîte mail de test (Mailpit) 54424. Ils sont décalés de 100 pour cohabiter avec une autre pile Supabase locale.

Les e-mails (récupération du mot de passe, confirmation) n'arrivent pas dans une vraie boîte : ouvre http://127.0.0.1:54424. Le port web 3000 est imposé, car c'est l'adresse de retour autorisée dans `supabase/config.jsonc`.

Tests : `dart run tool/check.dart` (analyse, tests de chaque package et de chaque app, scénarios d'acceptance). Valeurs d'exemple pour un autre environnement : `.env.example`.

Fonctions d'authentification (`packages/auth`) : inscription, connexion, déconnexion, mot de passe oublié (e-mail puis nouveau mot de passe). Les modèles d'e-mail sont dans `supabase/templates/`.

## Base de données

Les migrations sont dans `supabase/migrations/`. Elles créent `public.profiles`, l'enum des rôles et la RLS. Mise en ligne et hébergement : `docs/deploiement.md`.
