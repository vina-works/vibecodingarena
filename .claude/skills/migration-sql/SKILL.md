---
name: migration-sql
description: Écrire une migration Supabase (table, politique RLS, fonction) sans casser la sécurité. À utiliser pour toute modification du schéma.
---

# Migration SQL

1. `npx supabase migration new <nom_court>` crée `supabase/migrations/<horodatage>_<nom>.sql`.
2. Toute nouvelle table active la RLS dans la même migration : `alter table ... enable row level security;` puis des politiques explicites. Sans politique, personne n'a accès : c'est voulu. Retirer les droits par défaut (`revoke all ... from anon, authenticated`) et n'accorder que le nécessaire, colonne par colonne pour les `update` (modèle : `20261205100000_profiles_and_roles.sql`).
3. Un rôle ne modifie jamais son propre droit d'accès. Les changements sensibles passent par une fonction `security definer` avec `set search_path = ''` qui vérifie l'appelant (modèle : `set_user_role`).
4. Un `UPDATE` ou un `DELETE` sans filtre est refusé par l'API Supabase (PostgREST) mais **pas** par l'éditeur SQL, les migrations ni `seed.sql`, qui l'exécutent sur toute la table : toujours une clause `WHERE` (`where true` si on vise toutes les lignes, en connaissance de cause).
5. Migrations additives et rejouables quand c'est possible (`if not exists`). Jamais de modification d'une migration déjà appliquée : une nouvelle migration.
6. `npx supabase db reset` rejoue tout le schéma sur la base locale (Docker requis). Il n'y a pas de types générés : mettre à jour à la main les entités et le mapping de la couche `data/` concernée (dans `packages/<feature>/lib/src/data/`). Puis `dart run tool/check.dart`.
7. Écrire les tests de sécurité en pgTAP dans `supabase/tests/database/` (modèle : `profiles_rls.test.sql`) et les lancer avec `npx supabase test db`. Couvrir : lecture des lignes des autres, écriture d'une colonne protégée, appel d'une fonction réservée. Chaque tentative doit être refusée. Les tests ne comptent que leurs propres lignes, jamais toute la table.
8. Sur le serveur, les migrations s'appliquent via un tunnel SSH (voir `docs/deploiement.md`), jamais en collant du SQL à la main.
9. Aucune donnée personnelle réelle dans les migrations ni dans `seed.sql`.
