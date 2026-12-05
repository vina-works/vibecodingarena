# Inscriptions et tâche d'accompagnement

Ce document explique ce que fait la base quand une inscription à une activité est acceptée (FAM-14, ticket #24). Le code est dans `supabase/migrations/20261205160000_registration_creates_accompaniment_task.sql` (créateur de la tâche revu par `20261205180000_accompaniment_task_created_by_accepter.sql`), les tests dans `supabase/tests/database/registration_accompaniment.test.sql`.

## Ce qui se passe

1. Un membre du cercle propose une activité à son proche : une ligne `registrations` naît au statut `proposee`.
2. Quand l'inscription passe à `acceptee`, le trigger `registrations_create_accompaniment_task` crée une tâche `accompagnement` dans le planning du proche :
   - titre : « Accompagnement : » suivi du titre de l'activité ;
   - date : le début de l'activité ;
   - note : le lieu de l'activité ;
   - créateur : le membre du cercle qui accepte. Pour un appel serveur sans compte (seed, migration), c'est la personne qui a proposé l'inscription.
3. La tâche est liée à l'inscription par `registrations.task_id`.
4. Une inscription `refusee` ne crée rien.

## Pourquoi en base et pas dans l'app

La tâche doit exister quel que soit l'écran qui accepte : app Famille, app web, et plus tard l'écran de réponse de la personne aidée. Un trigger le garantit une fois pour toutes.

## Les règles du trigger

- Pas de doublon : repasser une inscription déjà `acceptee` à `acceptee` ne crée pas de seconde tâche. Si `task_id` est déjà rempli, le trigger ne fait rien.
- La fonction tourne en `security definer` et contourne donc la RLS de `tasks`. Pour ne rien ouvrir, elle ne crée une tâche que pour un membre du cercle du proche, ou pour un appel serveur sans compte (migration, seed).
- Personne ne peut appeler la fonction directement : seul le trigger s'en sert.

## Trigger « après » : ce qu'il faut savoir

Le trigger tourne après l'écriture (`after insert or update of status`), pas avant.

Pourquoi : la politique RLS `registrations_update` vérifie `task_id` avec la fonction `task_belongs_to_care_recipient`. Cette fonction ne voit pas une tâche créée pendant la même requête. Remplir `task_id` avant l'écriture ferait donc échouer la mise à jour. La requête de l'appelant passe d'abord la RLS avec `task_id` vide, puis le trigger crée la tâche et remplit `task_id` par une seconde mise à jour.

Conséquence pour le front : la réponse de la requête qui accepte (son `RETURNING`, ou le `select()` chaîné côté Supabase) montre encore `task_id` vide. Pour avoir la tâche liée, il faut relire l'inscription.

Choix de Terence, le 5 décembre 2026 : on garde cette version pour l'instant. Passer à un trigger « avant » demanderait de changer `task_belongs_to_care_recipient`, qui vient de #38.

## Ce qui reste ouvert

- vina-works/vibecodingarena#66 : la politique `registrations_insert` laisse créer une inscription directement en `acceptee`, ou liée à la tâche d'un autre proche. Elle sera restreinte au statut `proposee` sans `task_id`.
