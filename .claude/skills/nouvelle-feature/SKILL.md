---
name: nouvelle-feature
description: Ajouter une feature (package packages/<nom>) en respectant la clean architecture du projet. À utiliser dès qu'on crée une fonctionnalité métier, un écran avec des données ou un use case.
---

# Ajouter une feature

Lire d'abord `AGENTS.md` (anatomie d'une feature, règles de dépendance).

Chaque étape qui change un comportement suit « Tests d'abord » d'`AGENTS.md` : le test, le voir échouer, puis le code.

1. Créer le package `packages/<nom>/` (nom Dart `vca_<nom>`, `resolution: workspace`, à ajouter à `workspace:` dans le `pubspec.yaml` racine). Il contient `lib/src/domain/` (entities, repositories, usecases), `lib/src/data/repositories/`, `lib/src/presentation/`, `lib/src/composition.dart` et l'API publique `lib/vca_<nom>.dart`.
2. Écrire d'abord l'entité, le contrat de repository (`abstract interface class`) et le use case, avec son test et un faux repository (modèle : `packages/auth/test/auth_usecases_test.dart`). Un use case est une fonction `makeXxx({required Repository repository})` qui retourne une fonction. Les erreurs attendues se retournent en `Result` avec un `AppError` (`packages/shared`), on ne lève pas d'exception.
3. Si la feature stocke des données : suivre le skill `migration-sql` (RLS obligatoire).
4. Écrire le test de la data, puis l'implémentation `data/` (Supabase) qui respecte le contrat. Elle transforme les exceptions du SDK en `AppError` (modèle : `_guard` dans `supabase_auth_repository.dart`) et n'en laisse passer aucune vers le domain.
5. Câbler dans `composition.dart` : c'est le seul fichier qui connaît use cases et data.
6. Exposer l'API publique dans `lib/vca_<nom>.dart`. Les apps et les autres features n'importent que `package:vca_<nom>/vca_<nom>.dart`, jamais `src/`.
7. Écrire les tests widget, puis le contrôleur (`ChangeNotifier`) et les écrans dans `presentation/`, qui n'appellent que les use cases de `composition.dart`. Déclarer le package dans le `pubspec.yaml` de chaque app qui l'utilise et le brancher dans son `lib/app.dart`. Si un droit est nécessaire : ajouter la permission dans `packages/shared/lib/src/access/permissions.dart` avec son test (`packages/shared/test/access_test.dart`). Le front masque, la RLS protège : les deux sont obligatoires.
8. Lancer `dart run tool/check.dart`. `apps/mobile/test/architecture_test.dart` refuse toute violation de dépendance : ne pas contourner la règle, corriger la structure.

Texte visible en français, tutoiement (vouvoiement pour un texte que lit un aîné), sans emoji ni tiret cadratin.
