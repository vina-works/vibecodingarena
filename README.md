# Vibe Coding Arena

Application Flutter avec Supabase auto-hébergé sur tenkko. Architecture et conventions : `AGENTS.md`.

## Démarrer

```
flutter pub get
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://api.exemple.fr \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```

Valeurs d'exemple dans `.env.example`. Tests : `flutter analyze && flutter test`.

## Base de données

Les migrations sont dans `supabase/migrations/`. Elles créent `public.profiles`, l'enum des rôles et la RLS. Mise en ligne et hébergement : `docs/deploiement.md`.
