-- #168 : la base refuse aussi les espaces Unicode autour d'un centre d'intérêt.
--
-- #145 a posé care_recipient_interests_check pour que la base ne soit jamais
-- plus permissive que l'app. La règle des bords s'appuyait sur `\s`, dont la
-- classe dépend de la collation : selon la locale, U+00A0 (insécable) ou
-- U+202F (fine insécable) n'en font pas partie, alors que `trim()` en Dart les
-- retire et que `comparisonKey` (packages/shared) les efface aussi. Un
-- écrivain hors app (API, seed, Edge Function) pouvait donc enregistrer
-- « Musique » suivi d'une insécable : un intitulé que l'app ne rapprocherait
-- jamais de « Musique ».
--
-- La classe est maintenant explicite : les blancs ASCII et les espaces Unicode
-- que Dart retire. Comparaison par btrim plutôt que par expression régulière,
-- pour que le jeu de caractères se lise d'un coup d'œil. btrim prend un
-- ensemble de caractères, pas une plage : les cadratins sont donc écrits un
-- par un.

-- 1. La règle, avec la classe explicite des bords.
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
           or interest <> btrim(interest, U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000')
     );
$$;

-- 2. Les lignes d'avant la règle. L'app n'en écrit pas de hors bornes : aucune
--    n'est attendue. S'il y en a, elles sont ramenées dans les bornes plutôt
--    que de faire échouer une écriture ultérieure sur la fiche. Même
--    nettoyage que la migration #145, avec le jeu de caractères ci-dessus.
update public.care_recipients
   set interests = coalesce(
     (select array_agg(cleaned.value order by cleaned.position)
        from (
          select trimmed.value, trimmed.position
            from (
              select left(btrim(raw.value, U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000'), 60) as value,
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
