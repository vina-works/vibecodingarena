-- Tests pgTAP de la politique circle_members_delete (migration
-- 20261206010000_circle_members_delete_principal.sql, #106) : seul l'aidant
-- principal qui a accepté, ou le créateur de la personne aidée, retire un
-- membre du cercle. Chaque membre peut quitter le cercle.
-- Lancer : npx supabase test db
--
-- Un delete refusé par la RLS ne lève pas d'erreur : il ne supprime aucune
-- ligne. Chaque tentative est donc suivie d'un comptage en superutilisateur,
-- qui ne dépend pas de ce que l'appelant a le droit de lire. Après chaque
-- tentative refusée, le cercle est remis en place : chaque scénario part du
-- même cercle, même si la politique laissait passer une suppression.
begin;
select plan(20);

-- Données posées en superutilisateur : Paul a créé Rose sans être inscrit dans
-- son cercle. Léa en est la principale (a accepté), Mia et Noé sont membres
-- (ont accepté), Ana est aussi principale (a accepté), Ivan est invité (n'a pas
-- encore accepté), Hugo est invité comme principal mais n'a pas accepté. Mia a
-- créé Jean, sa propre mère, et en est la principale : être principal ailleurs
-- ne donne aucun droit dans le cercle de Rose.
insert into auth.users (id, email, raw_user_meta_data) values
  ('10600000-0000-0000-0000-0000000000a1', 'paul-depart@example.test', '{"display_name":"Paul"}'),
  ('10600000-0000-0000-0000-0000000000b2', 'mia-depart@example.test', '{"display_name":"Mia"}'),
  ('10600000-0000-0000-0000-0000000000c3', 'ivan-depart@example.test', '{"display_name":"Ivan"}'),
  ('10600000-0000-0000-0000-0000000000d4', 'lea-depart@example.test', '{"display_name":"Léa"}'),
  ('10600000-0000-0000-0000-0000000000e5', 'hugo-depart@example.test', '{"display_name":"Hugo"}'),
  ('10600000-0000-0000-0000-0000000000f6', 'noe-depart@example.test', '{"display_name":"Noé"}'),
  ('10600000-0000-0000-0000-0000000000f7', 'ana-depart@example.test', '{"display_name":"Ana"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('40600000-0000-0000-0000-000000000001', 'Rose', '10600000-0000-0000-0000-0000000000a1'),
  ('40600000-0000-0000-0000-000000000002', 'Jean', '10600000-0000-0000-0000-0000000000b2');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('40600000-0000-0000-0000-000000000002', '10600000-0000-0000-0000-0000000000b2', 'principal', now());

-- Remet le cercle de Rose dans son état de départ. Appelée sans jeton : les
-- triggers du cercle ne s'appliquent pas à un appel serveur.
create function pg_temp.reset_circle() returns void language sql as $$
  insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000d4', 'principal', now()),
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000b2', 'membre', now()),
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000f6', 'membre', now()),
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000f7', 'principal', now()),
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000c3', 'membre', null),
    ('40600000-0000-0000-0000-000000000001', '10600000-0000-0000-0000-0000000000e5', 'principal', null)
  on conflict (care_recipient_id, profile_id) do nothing;
$$;

-- Compte les lignes d'un profil dans le cercle de Rose.
create function pg_temp.rows_of(target uuid) returns int language sql as $$
  select count(*)::int from public.circle_members
   where care_recipient_id = '40600000-0000-0000-0000-000000000001'
     and profile_id = target;
$$;

do $$ begin perform pg_temp.reset_circle(); end $$;

-- 1. Mia, membre qui a accepté, ne retire pas Léa, la principale.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000d4'$$,
  'le delete de Mia sur la ligne de Léa ne lève pas d''erreur'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000d4'), 1,
  'un membre ne retire pas l''aidant principal');
do $$ begin perform pg_temp.reset_circle(); end $$;

-- 2. Mia, principale du cercle de Jean, ne retire pas Noé du cercle de Rose.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000f6'$$,
  'le delete de Mia sur la ligne de Noé ne lève pas d''erreur'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000f6'), 1,
  'un membre ne retire pas un autre membre');
do $$ begin perform pg_temp.reset_circle(); end $$;

-- 3. Ivan, invité qui n'a pas accepté, ne retire pas Mia.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000b2'$$,
  'le delete d''Ivan sur la ligne de Mia ne lève pas d''erreur'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000b2'), 1,
  'un invité ne retire pas un membre');
do $$ begin perform pg_temp.reset_circle(); end $$;

-- 4. Hugo, principal invité qui n'a pas accepté, ne retire pas Mia.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000b2'$$,
  'le delete d''Hugo sur la ligne de Mia ne lève pas d''erreur'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000b2'), 1,
  'un principal qui n''a pas accepté ne retire personne');
do $$ begin perform pg_temp.reset_circle(); end $$;

-- 5. Léa, principale qui a accepté, retire Mia, membre qui a accepté.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000b2'$$,
  'la principale lance le retrait de Mia'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000b2'), 0,
  'l''aidant principal retire un membre');

-- 5 bis. Léa retire Ana, une autre principale qui a accepté.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000f7'$$,
  'la principale lance le retrait d''Ana'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000f7'), 0,
  'un aidant principal retire un autre principal');

-- 6. Paul, créateur de Rose sans ligne dans le cercle, retire Hugo.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000e5'$$,
  'le créateur lance le retrait d''Hugo'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000e5'), 0,
  'le créateur de la personne aidée retire un membre');

-- 7. Noé, membre qui a accepté, quitte le cercle.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000f6","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000f6'$$,
  'Noé lance son départ'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000f6'), 0,
  'un membre quitte le cercle');

-- 8. Ivan refuse son invitation.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000c3'$$,
  'Ivan lance son refus'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000c3'), 0,
  'un invité refuse son invitation');

-- 9. Léa, la principale, quitte aussi le cercle.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10600000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select lives_ok(
  $$delete from public.circle_members
     where care_recipient_id = '40600000-0000-0000-0000-000000000001'
       and profile_id = '10600000-0000-0000-0000-0000000000d4'$$,
  'Léa lance son départ'
);

reset role;
set local request.jwt.claims = '';
select is(pg_temp.rows_of('10600000-0000-0000-0000-0000000000d4'), 0,
  'l''aidant principal quitte le cercle');

select * from finish();
rollback;
