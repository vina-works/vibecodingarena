-- #145 : la base vérifie les bornes des centres d'intérêt du proche.
--
-- #140 saisit care_recipients.interests (text[]) dans l'app, qui borne chaque
-- centre d'intérêt (addCareRecipientInterest, packages/circle). La base, elle,
-- acceptait n'importe quel tableau, alors que la ville a sa contrainte. Elle
-- refuse désormais, pour tout appel (API, seed, Edge Function) :
-- - un élément vide, null, ou de plus de 60 caractères ;
-- - un élément qui commence ou finit par un espace (espace, tabulation, retour
--   à la ligne...). C'est la classe `\s` de Postgres : selon la collation, elle
--   ne couvre pas les espaces insécables, que trim() retire en Dart. La base
--   est donc un peu moins stricte que l'app, jamais plus (#168) ;
-- - plus de 20 éléments, ou un tableau à plusieurs dimensions.
--
-- Le doublon reste vérifié par l'app seule (décision consignée sur #145) :
-- l'app compare par la clé de comparaison (comparisonKey, packages/shared :
-- sans casse, accents, espaces, tirets ni apostrophes), ce qu'une contrainte ne
-- reproduit pas sans une extension (unaccent) et une copie de la règle à
-- tenir en phase avec le Dart.

-- 1. La règle, dans une fonction : une contrainte check ne contient pas de
--    sous-requête, et il faut parcourir le tableau. La fonction ne lit aucune
--    table, elle est immutable.
--    Ses droits d'exécution restent ceux par défaut : la contrainte l'appelle
--    avec les droits de l'appelant, un revoke à authenticated ou à service_role
--    ferait échouer toute écriture d'une personne aidée. La fonction ne lit
--    rien et ne renvoie qu'un booléen : la laisser à anon ne livre rien.
create or replace function public.care_recipient_interests_valid(target_interests text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(array_ndims(target_interests), 1) = 1
     and cardinality(target_interests) <= 20
     and not exists (
       select 1 from unnest(target_interests) as interest
        where interest is null
           or char_length(interest) not between 1 and 60
           or interest ~ '^\s|\s$'
     );
$$;

-- 2. Les lignes d'avant la règle. L'app n'en écrit pas de hors bornes : aucune
--    n'est attendue. S'il y en a, on les ramène dans les bornes plutôt que de
--    faire échouer la migration : espaces retirés autour, éléments vides ou
--    null écartés, 60 caractères gardés au plus, les 20 premiers gardés. C'est
--    une perte de texte, assumée pour des lignes que l'app n'aurait pas écrites.
update public.care_recipients
   set interests = coalesce(
     (select array_agg(cleaned.value order by cleaned.position)
        from (
          select trimmed.value, trimmed.position
            from (
              select regexp_replace(
                       left(regexp_replace(raw.value, '^\s+|\s+$', '', 'g'), 60),
                       '\s+$', '') as value,
                     raw.position
                from unnest(interests) with ordinality as raw (value, position)
               where raw.value is not null
            ) as trimmed
           where trimmed.value <> ''
           order by trimmed.position
           limit 20
        ) as cleaned),
     '{}')
 where not public.care_recipient_interests_valid(interests);

-- 3. La contrainte. squawk demande de l'ajouter en not valid puis de la valider
--    dans une autre transaction : la migration tient en une seule, et la table
--    est petite, migrée hors trafic sur la pile tenkko (voir .squawk.toml).
--    L'ajout direct vérifie toutes les lignes, celles d'avant comprises.
alter table public.care_recipients
  -- squawk-ignore constraint-missing-not-valid
  add constraint care_recipients_interests_check
  check (public.care_recipient_interests_valid(interests));
