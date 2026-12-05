# vibecodingarena

Flutter (web, mobile) + Supabase auto-hébergé. Clean architecture, feature-first, sur le modèle de vina-works/saas-starter.

## Commandes

- `flutter pub get` : dépendances
<<<<<<< HEAD
- `flutter analyze && flutter test` : à lancer avant de conclure une tâche
- `npx supabase test db` : tests pgTAP de la sécurité (RLS) dans `supabase/tests/database/`, sur la pile locale
=======
- `flutter analyze && flutter test && flutter test acceptance` : à lancer avant de conclure une tâche
- `acceptance/` : scénarios écrits par un humain, protégés par CODEOWNERS. Une PR de ticket n'y touche jamais.
>>>>>>> origin/main
- `flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...` : lance l'app
- Sans les deux `--dart-define`, l'app affiche un écran « Configuration manquante ».

## Structure

- `lib/main.dart`, `lib/app.dart` : démarrage et MaterialApp uniquement.
- `lib/features/<feature>/` : une feature = un dossier autonome.
- `lib/shared/` : noyau partagé en Dart pur (`result`, `errors`, `access` = rôles et permissions) et `env`.
- `supabase/migrations/` : source de vérité du schéma et de la sécurité (RLS).
- `docs/deploiement.md` : Supabase auto-hébergé et image Docker sur tenkko.

## Anatomie d'une feature

```
features/<nom>/
  domain/
    entities/       entités et règles métier (Dart pur)
    repositories/   contrats : interfaces que la data doit implémenter
    usecases/       un fichier = un use case : makeXxx(repository: ...) => fonction qui retourne un Result
  data/
    repositories/   implémentations des contrats (Supabase...)
  presentation/     widgets, contrôleurs
  composition.dart  câblage : seul fichier qui connaît use cases ET data
  index.dart        API publique de la feature
```

## Règles (appliquées par `test/architecture_test.dart`)

Dépendances : `presentation -> domain <- data`. Le domain ne connaît personne.

1. domain n'importe ni Flutter, ni Supabase, ni data, ni presentation. Les use cases dépendent d'une INTERFACE de repository.
2. data implémente les repositories du domain ; pas de Flutter UI, pas de presentation.
3. presentation ne parle qu'aux use cases via `composition.dart`, jamais à data ni à Supabase.
4. Entre features : uniquement `features/<nom>/index.dart`. Pas d'import profond.
5. Les erreurs attendues se retournent en `Result<T>` avec un `AppError`, on ne lève pas d'exception pour la validation, l'auth ou la base.
6. Toute autorisation est aussi vérifiée côté base (RLS). Le front n'est jamais la seule barrière.

## Ajouter une feature

1. Créer `features/<nom>/` avec `domain/`, `data/`, `presentation/` + `composition.dart` + `index.dart`.
2. Écrire l'entité, le contrat de repository et le use case + son test avec un faux repository (voir `test/features/auth/auth_usecases_test.dart`) AVANT la data.
3. Si besoin de données : migration SQL avec RLS activée.
4. Brancher dans `app.dart`.

## Rôles

`user`, `client`, `moderator`, `admin` (`lib/shared/access`). Permissions explicites par rôle, pas de hiérarchie. Le rôle vit dans `public.profiles.role`, modifiable uniquement via la fonction SQL `set_user_role` (admin). Ajouter un rôle : enum SQL (nouvelle migration) + `AppRole` + `permissionsByRole`.

## Conventions

- Pas de secrets dans le dépôt. Seule la clé publishable Supabase passe par `--dart-define`. Jamais la clé secrète (service role).
- Un `UPDATE` ou un `DELETE` sans `WHERE` est refusé par l'API Supabase mais pas par une migration : toujours écrire un `WHERE`.
- Texte visible en français, tutoiement.
- Commits : Conventional Commits (`feat(auth): ...`), première ligne de 72 caractères maximum.

## Style d'écriture

Pour tout texte en français (docs, README, interface) : aucun emoji, aucun point médian, aucun tiret cadratin. Phrases courtes, concrètes, à la voix active.

## Skills et commandes pour les agents

Dans `.claude/` : commande `/commit` et skills `nouvelle-feature`, `migration-sql` et `recette`. Les lire avant de s'y prendre autrement. `.claude/settings.json` interdit la lecture des `.env` et le `git push --force`.
