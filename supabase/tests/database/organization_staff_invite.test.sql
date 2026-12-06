-- Tests pgTAP de la migration 20261205270000_organization_staff_invite.sql (#133).
-- Un membre d'une structure peut lister l'équipe et rattacher un collègue
-- existant par son e-mail via add_organization_staff_by_email. Aucun INSERT
-- direct sur organization_staff n'est ouvert.
begin;
select plan(12);

insert into auth.users (id, email, raw_user_meta_data) values
  ('17000000-0000-0000-0000-0000000000a1', 'alice-team@example.test', '{"display_name":"Alice"}'),
  ('17000000-0000-0000-0000-0000000000b2', 'bob-team@example.test', '{"display_name":"Bob"}'),
  ('17000000-0000-0000-0000-0000000000c3', 'carol-team@example.test', '{"display_name":"Carol"}'),
  ('17000000-0000-0000-0000-0000000000d4', 'dave-team@example.test', '{"display_name":"Dave"}');

insert into public.organizations (id, name, type, address) values
  ('27000000-0000-0000-0000-000000000001', 'CCAS Lille', 'ccas', '1 place Augustin Laurent, Lille'),
  ('27000000-0000-0000-0000-000000000002', 'Club des Saules', 'association', '2 rue des Saules, Lens');

insert into public.organization_staff (profile_id, organization_id, role) values
  ('17000000-0000-0000-0000-0000000000a1', '27000000-0000-0000-0000-000000000001', 'owner'),
  ('17000000-0000-0000-0000-0000000000d4', '27000000-0000-0000-0000-000000000002', 'owner');

-- 1. Anonyme refusé.
set local role anon;
select throws_ok(
  $$select * from public.list_organization_staff()$$,
  '42501', null,
  'anon ne liste pas le personnel'
);
select throws_ok(
  $$select * from public.add_organization_staff_by_email('carol-team@example.test')$$,
  '42501', null,
  'anon n''ajoute personne'
);

-- 2. Bob (sans structure) ne peut pas ajouter ni insérer directement.
set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select count(*)::int from public.list_organization_staff()),
  0,
  'un compte sans structure reçoit une liste vide'
);

select throws_ok(
  $$select * from public.add_organization_staff_by_email('carol-team@example.test')$$,
  '42501', null,
  'un compte sans structure ne peut pas rattacher quelqu''un'
);

select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('17000000-0000-0000-0000-0000000000b2', '27000000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'aucun INSERT direct possible sur organization_staff'
);

-- 3. Alice (CCAS Lille) ajoute Carol, puis échoue sur doublon, compte inconnu, ou déjà rattaché ailleurs.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$select * from public.add_organization_staff_by_email('  CAROL-TEAM@example.test  ')$$,
  'Alice rattache Carol à sa structure'
);

select is(
  (select string_agg(display_name, ', ' order by display_name)
   from public.list_organization_staff()),
  'Alice, Carol',
  'Alice voit Alice et Carol dans l''équipe'
);

select throws_ok(
  $$select * from public.add_organization_staff_by_email('carol-team@example.test')$$,
  '23505', null,
  'un compte déjà membre de la même structure est refusé'
);

select throws_ok(
  $$select * from public.add_organization_staff_by_email('dave-team@example.test')$$,
  '42501', null,
  'impossible de rattacher un compte déjà dans une autre structure'
);

select throws_ok(
  $$select * from public.add_organization_staff_by_email('inconnu@example.test')$$,
  'P0002', null,
  'un e-mail inconnu est refusé'
);

-- 4. Carol est désormais rattachée au CCAS Lille et voit l'équipe.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  public.my_organization_id(),
  '27000000-0000-0000-0000-000000000001'::uuid,
  'my_organization_id() retourne CCAS Lille pour Carol'
);

select is(
  (select count(*)::int from public.list_organization_staff()),
  2,
  'Carol voit les 2 membres de CCAS Lille'
);

select * from finish();
rollback;
