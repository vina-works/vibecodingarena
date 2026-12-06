-- Tests pgTAP de la migration 20261207100300_organization_staff_roles.sql (PR 5).
-- Vérifie le rôle owner/agent sur organization_staff :
-- - create_organization crée le créateur en 'owner'
-- - add_organization_staff_by_email ajoute en 'agent' et est réservé à 'owner'
-- - remove_organization_staff est réservé à 'owner' et refuse de retirer le dernier 'owner'
begin;
select plan(12);

insert into auth.users (id, email, raw_user_meta_data) values
  ('18000000-0000-0000-0000-0000000000a1', 'alice-role@example.test', '{"display_name":"Alice"}'),
  ('18000000-0000-0000-0000-0000000000b2', 'bob-role@example.test', '{"display_name":"Bob"}'),
  ('18000000-0000-0000-0000-0000000000c3', 'carol-role@example.test', '{"display_name":"Carol"}'),
  ('18000000-0000-0000-0000-0000000000d4', 'dave-role@example.test', '{"display_name":"Dave"}');

-- 1. Alice crée une structure via create_organization : elle devient 'owner'.
set local role authenticated;

-- Les types réservés à l'import restent refusés (20261206120000) : une
-- redéfinition de create_organization ne doit pas rouvrir cette porte.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.create_organization('Office bidon', 'office_tourisme', '2 rue Test, Lille')$$,
  '22023', null,
  'create_organization refuse un type de structure réservé à l''import'
);

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$select public.create_organization('CCAS Roubaix', 'ccas', '17 grand place, Roubaix')$$,
  'Alice crée sa structure via create_organization'
);

select is(
  (select role from public.organization_staff
   where profile_id = '18000000-0000-0000-0000-0000000000a1'),
  'owner',
  'create_organization attribue le rôle owner au créateur'
);

-- 2. Alice (owner) rattache Bob : Bob reçoit le rôle 'agent'.
select lives_ok(
  $$select * from public.add_organization_staff_by_email('bob-role@example.test')$$,
  'owner peut ajouter un membre par e-mail'
);

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select role from public.organization_staff
   where profile_id = '18000000-0000-0000-0000-0000000000b2'),
  'agent',
  'add_organization_staff_by_email attribue le rôle agent'
);

-- 3. Bob (agent) ne peut ni ajouter Carol, ni retirer Alice ou lui-même.
select throws_ok(
  $$select * from public.add_organization_staff_by_email('carol-role@example.test')$$,
  '42501', null,
  'un agent ne peut pas ajouter un autre membre'
);

select throws_ok(
  $$select public.remove_organization_staff('18000000-0000-0000-0000-0000000000a1'::uuid)$$,
  '42501', null,
  'un agent ne peut pas retirer un membre'
);

-- 4. Anonyme ne peut pas appeler remove_organization_staff.
set local role anon;
select throws_ok(
  $$select public.remove_organization_staff('18000000-0000-0000-0000-0000000000b2'::uuid)$$,
  '42501', null,
  'anon ne peut pas retirer un membre'
);

-- 5. Alice (owner) ne peut pas se retirer car elle est le dernier owner.
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$select public.remove_organization_staff('18000000-0000-0000-0000-0000000000a1'::uuid)$$,
  '42501', null,
  'impossible de retirer le dernier owner'
);

-- 6. Alice (owner) ne peut pas retirer un compte hors de sa structure.
select throws_ok(
  $$select public.remove_organization_staff('18000000-0000-0000-0000-0000000000d4'::uuid)$$,
  'P0002', null,
  'impossible de retirer un membre absent de sa structure'
);

-- 7. Alice (owner) peut retirer Bob (agent).
select lives_ok(
  $$select public.remove_organization_staff('18000000-0000-0000-0000-0000000000b2'::uuid)$$,
  'owner peut retirer un agent de sa structure'
);

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  public.my_organization_id(),
  null::uuid,
  'Bob retiré n''est plus rattaché à aucune structure'
);

select * from finish();
rollback;
