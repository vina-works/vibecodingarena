---
name: nouvelle-feature
description: Ajouter une feature (dossier lib/features/<nom>) en respectant la clean architecture du projet. À utiliser dès qu'on crée une fonctionnalité métier, un écran avec des données ou un use case.
---

# Ajouter une feature

Lire d'abord `AGENTS.md` (anatomie d'une feature, règles de dépendance).

1. Créer `lib/features/<nom>/` avec `domain/` (entities, repositories, usecases), `data/repositories/`, `presentation/`, `composition.dart`, `index.dart`.
2. Écrire d'abord l'entité, le contrat de repository (`abstract interface class`) et le use case, avec son test et un faux repository (modèle : `test/features/auth/auth_usecases_test.dart`). Un use case est une fonction `makeXxx({required Repository repository})` qui retourne une fonction. Les erreurs attendues se retournent en `Result` avec un `AppError` (`lib/shared/`), on ne lève pas d'exception.
3. Si la feature stocke des données : suivre le skill `migration-sql` (RLS obligatoire).
4. Écrire l'implémentation `data/` (Supabase) qui respecte le contrat. Elle transforme les exceptions du SDK en `AppError` (modèle : `_guard` dans `supabase_auth_repository.dart`) et n'en laisse passer aucune vers le domain.
5. Câbler dans `composition.dart` : c'est le seul fichier qui connaît use cases et data.
6. Exposer l'API publique dans `index.dart`. Les autres features n'importent que `features/<nom>/index.dart`.
7. Écrire le contrôleur (`ChangeNotifier`) et les écrans dans `presentation/`, qui n'appellent que les use cases de `composition.dart`. Brancher dans `lib/app.dart`. Si un droit est nécessaire : ajouter la permission dans `lib/shared/access/permissions.dart` avec son test (`test/shared_access_test.dart`). Le front masque, la RLS protège : les deux sont obligatoires.
8. Lancer `flutter analyze && flutter test`. `test/architecture_test.dart` refuse toute violation de dépendance : ne pas contourner la règle, corriger la structure.

Texte visible en français, tutoiement, sans emoji ni tiret cadratin.
