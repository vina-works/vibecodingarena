-- Tests pgTAP du trigger circle_members_guard_role (migration
-- 20261205220000_circle_role_guard.sql, #99) : seul l'aidant principal change
-- un rôle dans le cercle.
-- Lancer : npx supabase test db
begin;
select plan(12);

-- Données posées en superutilisateur : Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté), Ivan est invité (n'a pas encore accepté), Zoé
-- n'est dans aucun cercle. Hugo est invité comme principal mais n'a pas accepté :
-- tant qu'il n'a pas accepté, il ne change aucun rôle.
insert into auth.users (id, email, raw_user_meta_data) values
  ('13000000-0000-0000-0000-0000000000e5', 'hugo-role@example.test', '{"display_name":"Hugo"}'),
  ('13000000-0000-0000-0000-0000000000a1', 'paul-role@example.test', '{"display_name":"Paul"}'),
  ('13000000-0000-0000-0000-0000000000b2', 'mia-role@example.test', '{"display_name":"Mia"}'),
  ('13000000-0000-0000-0000-0000000000c3', 'ivan-role@example.test', '{"display_name":"Ivan"}'),
  ('13000000-0000-0000-0000-0000000000d4', 'zoe-role@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('43000000-0000-0000-0000-000000000001', 'Rose', '13000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000e5', 'principal', null);

set local role authenticated;

-- Hugo, principal invité qui n'a pas accepté.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

-- 0. Hugo ne change pas le rôle de Mia avant d'avoir accepté. Depuis #158, il
--    ne fait plus partie du cercle (is_in_circle) : la RLS ne lui montre pas la
--    ligne de Mia, l'update ne touche aucune ligne. On relit le rôle.
update public.circle_members set role = 'principal'
 where care_recipient_id = '43000000-0000-0000-0000-000000000001'
   and profile_id = '13000000-0000-0000-0000-0000000000b2';
reset role;
select is(
  (select role from public.circle_members
    where care_recipient_id = '43000000-0000-0000-0000-000000000001'
      and profile_id = '13000000-0000-0000-0000-0000000000b2'),
  'membre',
  'un principal qui n''a pas accepté ne change aucun rôle'
);
set local role authenticated;

-- Mia, membre qui a accepté.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 0 bis. Mia ne se promeut pas par un upsert sur sa propre ligne. Depuis #158,
--        la politique circle_members_insert refuse la ligne proposée avant le
--        conflit : l'erreur vient de la RLS, plus du garde de rôle.
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000b2', 'membre')
    on conflict (care_recipient_id, profile_id) do update set role = 'principal'$$,
  '42501', null,
  'un membre ne se promeut pas par un upsert'
);

-- 1. Mia ne se promeut pas elle-même.
select throws_ok(
  $$update public.circle_members set role = 'principal'
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000b2'$$,
  '42501', 'only the principal caregiver can change a role',
  'un membre ne se promeut pas principal'
);

-- 2. Mia ne promeut pas Ivan.
select throws_ok(
  $$update public.circle_members set role = 'principal'
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000c3'$$,
  '42501', 'only the principal caregiver can change a role',
  'un membre ne promeut pas un autre membre'
);

-- 3. Mia ne rétrograde pas Paul.
select throws_ok(
  $$update public.circle_members set role = 'membre'
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000a1'$$,
  '42501', 'only the principal caregiver can change a role',
  'un membre ne change pas le rôle du principal'
);

-- 4. Mia n'invite pas Zoé directement comme principal.
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000d4', 'principal')$$,
  '42501', 'only the principal caregiver can change a role',
  'un membre n''invite pas quelqu''un comme principal'
);

-- 5. Mia n'invite plus Zoé par une ligne en attente, même comme simple
--    membre : on invite par lien depuis #158.
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000d4', 'membre')$$,
  '42501', null,
  'un membre ne crée plus de ligne en attente'
);

-- Ivan, invité qui n'a pas encore accepté.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

-- 6. Ivan ne se promeut pas sur sa propre ligne. Sans joined_at : depuis
--    #158, ce seul droit de colonne retiré lèverait l'erreur avant le garde.
select throws_ok(
  $$update public.circle_members set role = 'principal'
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000c3'$$,
  '42501', 'only the principal caregiver can change a role',
  'un invité ne se promeut pas principal'
);

-- 7. Ivan n'accepte plus sa ligne en attente en remplissant joined_at :
--    l'ancien chemin est fermé (#158), il rejoint par un lien.
select throws_ok(
  $$update public.circle_members set joined_at = now()
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000c3'$$,
  '42501', null,
  'un invité ne remplit plus lui-même son joined_at'
);

-- Paul, principal.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

-- 8. Paul promeut Mia.
select lives_ok(
  $$update public.circle_members set role = 'principal'
     where care_recipient_id = '43000000-0000-0000-0000-000000000001'
       and profile_id = '13000000-0000-0000-0000-0000000000b2'$$,
  'le principal change le rôle d''un membre'
);

select is(
  (select role from public.circle_members
    where care_recipient_id = '43000000-0000-0000-0000-000000000001'
      and profile_id = '13000000-0000-0000-0000-0000000000b2'),
  'principal',
  'le rôle de Mia est bien principal'
);

-- Zoé crée sa propre personne aidée : comme l'app mobile, elle s'inscrit principal.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

insert into public.care_recipients (id, full_name, created_by) values
  ('43000000-0000-0000-0000-000000000002', 'Jean', '13000000-0000-0000-0000-0000000000d4');

-- 10. Le créateur s'inscrit principal de son cercle.
select lives_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
    values ('43000000-0000-0000-0000-000000000002', '13000000-0000-0000-0000-0000000000d4', 'principal', now())$$,
  'le créateur s''inscrit principal de son cercle'
);

select * from finish();
rollback;
