-- Tests pgTAP de la contrainte sur les centres d'intérêt (migration
-- 20261206030000_care_recipient_interests_check.sql, #145) : chaque centre
-- d'intérêt fait de 1 à 60 caractères, sans espaces autour, 20 au plus. Le
-- doublon reste vérifié par l'app seule.
-- Lancer : npx supabase test db
begin;
select plan(18);

-- Paula, aidante principale de Rose.
insert into auth.users (id, email, raw_user_meta_data) values
  ('14500000-0000-0000-0000-0000000000a1', 'paula-interets@example.test', '{"display_name":"Paula"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('44500000-0000-0000-0000-000000000001', 'Rose', '14500000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('44500000-0000-0000-0000-000000000001', '14500000-0000-0000-0000-0000000000a1', 'principal', now());

-- 1. La contrainte existe et vérifie toutes les lignes.
select ok(
  exists (
    select 1 from pg_constraint
     where conrelid = 'public.care_recipients'::regclass
       and conname = 'care_recipients_interests_check'
       and contype = 'c'
       and convalidated
  ),
  'la contrainte care_recipients_interests_check existe et est validée'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"14500000-0000-0000-0000-0000000000a1","role":"authenticated"}';

-- 2. Ce que l'app écrit passe, par un compte connecté : la fonction de la
--    contrainte reste exécutable par lui.
select lives_ok(
  $$update public.care_recipients set interests = array['Musique', 'Jeux de cartes', 'Café']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  'des centres d''intérêt valables sont acceptés'
);

select is(
  (select interests from public.care_recipients where id = '44500000-0000-0000-0000-000000000001'),
  array['Musique', 'Jeux de cartes', 'Café'],
  'les centres d''intérêt sont bien enregistrés'
);

select lives_ok(
  $$update public.care_recipients set interests = '{}'
     where id = '44500000-0000-0000-0000-000000000001'$$,
  'aucun centre d''intérêt est accepté'
);

select lives_ok(
  $$update public.care_recipients set interests = array['J', repeat('é', 60)]
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '1 et 60 caractères sont acceptés, comptés en caractères et non en octets'
);

select lives_ok(
  $$update public.care_recipients
       set interests = array(select 'Centre ' || n from generate_series(1, 20) as n)
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '20 centres d''intérêt sont acceptés'
);

-- 3. Le doublon n'est pas vérifié par la base : l'app compare sans casse ni
--    accents, ce qu'une contrainte ne fait pas simplement.
select lives_ok(
  $$update public.care_recipients set interests = array['Musique', 'musique']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  'la base laisse le doublon à l''app'
);

-- 4. Ce qui sort des bornes est refusé.
select throws_ok(
  $$update public.care_recipients
       set interests = array(select 'Centre ' || n from generate_series(1, 21) as n)
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  '21 centres d''intérêt sont refusés'
);

select throws_ok(
  $$update public.care_recipients set interests = array[repeat('a', 61)]
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un centre d''intérêt de 61 caractères est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = array['Musique', '']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un centre d''intérêt vide est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = array[' Musique']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un espace devant est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = array['Musique ']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un espace derrière est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = array[E'Musique\n']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un retour à la ligne derrière est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = array[E'\tMusique']
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'une tabulation devant est refusée'
);

select throws_ok(
  $$update public.care_recipients set interests = array['Musique', null]
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un élément null est refusé'
);

select throws_ok(
  $$update public.care_recipients set interests = '{{"Musique","Jeux"},{"Café","Lecture"}}'
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un tableau à deux dimensions est refusé'
);

-- 5. La création d'une personne aidée est vérifiée aussi.
select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, interests)
    values ('Jean', '14500000-0000-0000-0000-0000000000a1', array[' Jeux'])$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'une personne aidée ne naît pas avec un centre d''intérêt hors des bornes'
);

-- 6. Sans compte (seed, Edge Function), la règle tient aussi.
reset role;
set local request.jwt.claims = '';

select throws_ok(
  $$update public.care_recipients set interests = array[repeat('a', 61)]
     where id = '44500000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "care_recipients" violates check constraint "care_recipients_interests_check"',
  'un appel serveur n''écrit pas de centre d''intérêt hors des bornes'
);

select * from finish();
rollback;
