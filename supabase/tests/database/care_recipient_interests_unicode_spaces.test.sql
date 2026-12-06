-- Tests pgTAP des espaces Unicode autour d'un centre d'intérêt (#168,
-- migration 20261206140000_care_recipient_interests_unicode_spaces.sql) : la
-- contrainte refuse un intitulé entouré d'une espace que `trim()` retire en
-- Dart, y compris l'insécable et la fine insécable, que `\s` ne couvre pas
-- selon la collation. Un tel intitulé ne doit jamais entrer en base, même par
-- un écrivain hors app (seed, Edge Function).
-- Lancer : npx supabase test db
begin;
select plan(6);

select ok(
  public.care_recipient_interests_valid(array['Musique', 'Jardinage']),
  'deux intitulés sans espace passent'
);

select ok(
  not public.care_recipient_interests_valid(array['Musique ', 'Jardinage']),
  'un espace ASCII en fin est refusé, comme avant #168'
);

select ok(
  not public.care_recipient_interests_valid(array[U&'Musique\00A0']),
  'une espace insécable en fin est refusée'
);

select ok(
  not public.care_recipient_interests_valid(array[U&'Musique\202F']),
  'une fine insécable en fin est refusée'
);

select ok(
  not public.care_recipient_interests_valid(array[U&'\00A0']),
  'un intitulé fait d''une seule insécable est refusé'
);

-- Un écrivain hors app bute sur la contrainte, pas seulement l'écran.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a9', 'espaces-unicode@example.test',
   '{"display_name":"Paula"}');

select throws_ok(
  $sql$
    insert into public.care_recipients (id, full_name, created_by, interests)
    values ('46000000-0000-0000-0000-0000000000a9', 'Éliane',
            '16000000-0000-0000-0000-0000000000a9', array[U&'Musique\00A0'])
  $sql$,
  '23514', null, 'la contrainte refuse une insécable à l''insertion'
);

select * from finish();
rollback;
