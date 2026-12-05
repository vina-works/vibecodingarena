# vibecodingarena

Monorepo Flutter + Supabase auto-hébergé. Clean architecture, feature-first, sur le modèle de vina-works/saas-starter.

Trois front ends à terme : une app Flutter web et deux apps Flutter mobile. Ils partagent les mêmes features (`packages/`) et le même backend (`supabase/`). Aujourd'hui seule la première app mobile existe (`apps/mobile`).

## Commandes

- `flutter pub get` : dépendances de tout le workspace (à lancer à la racine)
- `dart run tool/check.dart` : analyse, tests des packages et des apps, scénarios d'acceptance. À lancer avant de conclure une tâche.
- `cd apps/mobile && flutter test acceptance` : les scénarios d'une app seule
- `npx supabase test db` : tests pgTAP de la sécurité (RLS) dans `supabase/tests/database/`, sur la pile locale
- `cd apps/mobile && flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...` : lance l'app
- Sans les deux `--dart-define`, l'app affiche un écran « Configuration manquante ».

## Structure

```
apps/                  les front ends (un dossier = une app Flutter)
  mobile/              première app mobile : lib/main.dart, lib/app.dart, acceptance/, test/
packages/              le code partagé
  shared/              noyau en Dart pur : result, errors, access (rôles et permissions), env
  auth/                une feature = un package (voir l'anatomie ci-dessous)
supabase/              le backend : migrations (schéma et RLS), tests pgTAP, modèles d'e-mail
docs/deploiement.md    Supabase auto-hébergé et image Docker sur tenkko
tool/check.dart        vérification complète du monorepo
pubspec.yaml           racine du workspace pub : liste les apps et les packages
```

- Une app ne contient que le démarrage (`main.dart`), le câblage (`app.dart`) et ce qui lui est propre. La logique métier vit dans les packages.
- `acceptance/` est un dossier par app : `apps/<app>/acceptance/`, écrit par un humain, protégé par CODEOWNERS. Une PR de ticket n'y touche jamais.
- `supabase/migrations/` est la source de vérité du schéma et de la sécurité (RLS).
- Ajouter une app : `apps/<nom>/` avec `resolution: workspace` dans son pubspec, à lister dans `workspace:` à la racine.

## Anatomie d'une feature

Une feature est un package Dart : `packages/<nom>` (nom Dart `vca_<nom>`).

```
packages/<nom>/
  pubspec.yaml
  lib/
    vca_<nom>.dart            API publique : ce que les apps et les autres features ont le droit d'importer
    src/
      domain/
        entities/             entités et règles métier (Dart pur)
        repositories/         contrats : interfaces que la data doit implémenter
        usecases/             un fichier = un use case : makeXxx(repository: ...) => fonction qui retourne un Result
      data/
        repositories/         implémentations des contrats (Supabase...)
      presentation/           widgets, contrôleurs
      composition.dart        câblage : seul fichier qui connaît use cases ET data
  test/
```

## Règles (appliquées par `apps/mobile/test/architecture_test.dart`)

Dépendances : `presentation -> domain <- data`. Le domain ne connaît personne.

1. domain n'importe ni Flutter, ni Supabase, ni data, ni presentation. Les use cases dépendent d'une INTERFACE de repository.
2. data implémente les repositories du domain ; pas de Flutter UI, pas de presentation.
3. presentation ne parle qu'aux use cases via `composition.dart`, jamais à data ni à Supabase.
4. Entre packages et depuis les apps : uniquement `package:vca_<nom>/vca_<nom>.dart`, jamais `package:vca_<nom>/src/...`.
5. `packages/shared` reste en Dart pur et ne connaît aucune feature.
6. Les erreurs attendues se retournent en `Result<T>` avec un `AppError`, on ne lève pas d'exception pour la validation, l'auth ou la base.
7. Toute autorisation est aussi vérifiée côté base (RLS). Le front n'est jamais la seule barrière.

## Ajouter une feature

1. Créer `packages/<nom>/` (pubspec avec `resolution: workspace`, ajout dans `workspace:` du pubspec racine) avec `lib/src/{domain,data,presentation}`, `composition.dart` et `lib/vca_<nom>.dart`.
2. Écrire l'entité, le contrat de repository et le use case + son test avec un faux repository (voir `packages/auth/test/auth_usecases_test.dart`) AVANT la data.
3. Si besoin de données : migration SQL avec RLS activée dans `supabase/migrations/`.
4. Déclarer le package dans le pubspec de chaque app concernée et le brancher dans son `app.dart`.

## Rôles

`user`, `client`, `moderator`, `admin` (`packages/shared/lib/src/access`). Permissions explicites par rôle, pas de hiérarchie. Le rôle vit dans `public.profiles.role`, modifiable uniquement via la fonction SQL `set_user_role` (admin). Ajouter un rôle : enum SQL (nouvelle migration) + `AppRole` + `permissionsByRole`.

## Conventions

- Pas de secrets dans le dépôt. Seule la clé publishable Supabase passe par `--dart-define`. Jamais la clé secrète (service role).
- Un `UPDATE` ou un `DELETE` sans `WHERE` est refusé par l'API Supabase mais pas par une migration : toujours écrire un `WHERE`.
- Texte visible en français, tutoiement.
- Commits : Conventional Commits (`feat(auth): ...`), première ligne de 72 caractères maximum.

## Style d'écriture

Pour tout texte en français (docs, README, interface) : aucun emoji, aucun point médian, aucun tiret cadratin. Phrases courtes, concrètes, à la voix active.

## Skills et commandes pour les agents

Dans `.claude/` : commande `/commit` et skills `nouvelle-feature`, `migration-sql` et `recette`. Les lire avant de s'y prendre autrement. `.claude/settings.json` interdit la lecture des `.env` et le `git push --force`.
