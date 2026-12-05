# Vibe Coding Arena

Application Flutter avec Supabase auto-hébergé sur tenkko. Architecture et conventions : `AGENTS.md`.

## Démarrer en local

Prérequis : Flutter et Docker Desktop.

```
npx supabase start
flutter run -d chrome --web-port 3000   --dart-define=SUPABASE_URL=http://127.0.0.1:54421   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH
```

La clé ci-dessus est la clé publique par défaut de la pile locale, sans valeur hors de ta machine. Si elle change, `npx supabase status` affiche la bonne.

Ports locaux : API 54421, base 54422, Studio 54423, boîte mail de test (Mailpit) 54424. Ils sont décalés de 100 pour cohabiter avec une autre pile Supabase locale.

Les e-mails (récupération du mot de passe, confirmation) n'arrivent pas dans une vraie boîte : ouvre http://127.0.0.1:54424. Le port web 3000 est imposé, car c'est l'adresse de retour autorisée dans `supabase/config.jsonc`.

Tests : `flutter analyze && flutter test`. Valeurs d'exemple pour un autre environnement : `.env.example`.

Fonctions d'authentification : inscription, connexion, déconnexion, mot de passe oublié (e-mail puis nouveau mot de passe). Les modèles d'e-mail sont dans `supabase/templates/`.

## Base de données

Les migrations sont dans `supabase/migrations/`. Elles créent `public.profiles`, l'enum des rôles et la RLS. Mise en ligne et hébergement : `docs/deploiement.md`.
