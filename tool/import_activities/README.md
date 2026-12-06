# Import des activités

Charge dans la base les activités pour les aînés d'un classeur source (agendas de mairies, d'offices de tourisme, de médiathèques) et les structures qui les publient.

Le classeur contient des données réelles (téléphones, e-mails, adresses). Il reste hors du dépôt, comme le SQL généré.

## Prérequis

La migration `20261206120000_activity_import_schema.sql` est appliquée (colonnes `external_id`, tarif, position, liens, types de structure élargis, places facultatives). L'app doit aussi savoir lire des places vides avant que ces lignes arrivent sur tenkko.

## Générer le SQL

```
python tool/import_activities/import_activities.py CLASSEUR.xlsx --out ../import.sql --today 2026-12-06
```

Écris le SQL hors du dépôt : il contient des données réelles (le `.gitignore` bloque `import.sql` et `*.xlsx` en filet de sécurité, pas en règle).

Le script ne se connecte à aucune base. Il écrit une transaction unique et rejouable (`on conflict (external_id) do update`) et affiche ce qu'il a sauté et pourquoi.

Ce qu'il garde : les activités au score seniors 2 ou plus, une seule fois par identifiant, qui ne sont pas terminées à la date `--today`, avec leur structure. Les doublons et les modèles de catalogue sont sautés.

## Choix à connaître

- Heures : la source ne donne jamais l'heure de fin et rarement l'heure de début. Sans heure, l'activité va de 00 h 00 au soir du dernier jour. Avec une heure, un événement d'un jour finit à son début. Les heures sont lues en heure de Paris.
- Dates séparées : quand la source donne plusieurs dates (« 14 septembre et 31 décembre »), elle ne garde que la première et la dernière. Le texte des dates est ajouté à la description (« Dates : ... »), et l'horaire reste la période complète.
- Accessibilité : `accessible_pmr` vaut `Oui` pour « de plain-pied » ; toute autre valeur, ou aucune, donne « non ».
- Rejeu : le SQL met à jour les lignes déjà chargées (même `external_id`), sauf la structure organisatrice et les places d'une activité. Une activité disparue de la source n'est pas retirée de la base.
- Bornes : un nom, un lieu ou une adresse trop court prend le nom de la structure, puis son identifiant ; une ligne dont l'identifiant dépasse 120 caractères ou dont le score n'est pas un entier est sautée et comptée.
- Places : vides (`capacity` est null), la source ne les donne pas.
- Thèmes : écrits en français. Quatre reprennent ceux de l'app (`Numérique`, `Atelier créatif`, `Sport doux`, `Sortie`), les autres sont nouveaux et n'ont pas encore de filtre dans le catalogue.
- Adresse d'une structure : adresse, code postal et commune de la source ; « Adresse non communiquée » quand elle n'en donne aucune (c'est le cas de la plupart des agendas).
- Images : aucune. La colonne `photos` est la galerie publiée après l'activité, et la source n'autorise pas la republication des visuels des sites de mairies.

## Appliquer sur la pile locale

```
npx supabase db reset
docker exec -i supabase_db_vibecodingarena psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q < ../import.sql
```

## Appliquer sur tenkko

Même chemin que les migrations (voir `docs/deploiement.md`), une fois la migration appliquée et l'app déployée :

```
cat ../import.sql | ssh tenkko 'docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q'
```

## Tests

```
python -m unittest discover -s tool/import_activities
```

Le classeur de test est fabriqué dans le test : aucune donnée réelle. Ces tests ne tournent pas encore dans `dart run tool/check.dart`.
