-- Tests pgTAP du rattachement à une structure (migration
-- 20261205200000_organization_staff.sql, #85) : il vit dans organization_staff,
-- plus dans profiles, et seul create_organization l'écrit.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(16);

-- Alice crée sa structure, Bob n'en a pas, Carol est rattachée à une autre.
insert into auth.users (id, email, raw_user_meta_data) values
  ('14000000-0000-0000-0000-0000000000a1', 'alice-staff@example.test', '{"display_name":"Alice"}'),
  ('14000000-0000-0000-0000-0000000000b2', 'bob-staff@example.test', '{"display_name":"Bob"}'),
  ('14000000-0000-0000-0000-0000000000c3', 'carol-staff@example.test', '{"display_name":"Carol"}');

-- En superutilisateur, la structure de Carol et son rattachement se posent en direct.
insert into public.organizations (id, name, type, address) values
  ('24000000-0000-0000-0000-000000000009', 'CCAS des Charmes', 'ccas', '9 rue des Charmes, Béthune');
insert into public.organization_staff (profile_id, organization_id) values
  ('14000000-0000-0000-0000-0000000000c3', '24000000-0000-0000-0000-000000000009');

-- 1. Le schéma : la colonne a quitté profiles, la table n'ouvre que la lecture.
select hasnt_column(
  'public', 'profiles', 'organization_id',
  'profiles n''a plus de colonne organization_id'
);

select table_privs_are(
  'public', 'organization_staff', 'authenticated', array['SELECT'],
  'Un compte connecté n''a que la lecture sur organization_staff'
);

select table_privs_are(
  'public', 'organization_staff', 'anon', array[]::text[],
  'Un visiteur anonyme n''a aucun droit sur organization_staff'
);

-- 2. Un visiteur anonyme ne lit rien.
set local role anon;
select throws_ok(
  $$select * from public.organization_staff$$,
  '42501', null,
  'anon ne lit pas organization_staff'
);

-- 3. Alice crée sa structure : create_organization la rattache.
set local role authenticated;
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

do $$
begin
  perform set_config(
    'test.alice_org',
    public.create_organization('Club des Peupliers', 'association', '4 rue des Peupliers, Béthune')::text,
    true
  );
end
$$;

select is(
  (select organization_id from public.organization_staff
   where profile_id = '14000000-0000-0000-0000-0000000000a1'),
  current_setting('test.alice_org')::uuid,
  'create_organization rattache Alice à sa structure dans organization_staff'
);

select is(
  public.my_organization_id(),
  current_setting('test.alice_org')::uuid,
  'my_organization_id() lit le rattachement d''Alice'
);

select is(
  (select count(*)::int from public.organization_staff
   where profile_id = '14000000-0000-0000-0000-0000000000c3'),
  0,
  'Alice ne lit pas le rattachement de Carol'
);

select throws_ok(
  $$select public.create_organization('Club bis', 'association', '5 rue des Peupliers, Béthune')$$,
  '42501', 'already attached to an organization',
  'Alice, déjà rattachée, ne crée pas une seconde structure'
);

-- 4. Aucune écriture directe, même sur sa propre ligne.
select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('14000000-0000-0000-0000-0000000000b2', current_setting('test.alice_org')::uuid)$$,
  '42501', null,
  'Alice ne rattache pas Bob à sa structure en écrivant organization_staff'
);

select throws_ok(
  $$update public.organization_staff
    set organization_id = '24000000-0000-0000-0000-000000000009'
    where profile_id = '14000000-0000-0000-0000-0000000000a1'$$,
  '42501', null,
  'Alice ne change pas de structure en modifiant sa ligne'
);

select throws_ok(
  $$delete from public.organization_staff
    where profile_id = '14000000-0000-0000-0000-0000000000a1'$$,
  '42501', null,
  'Alice ne supprime pas son rattachement'
);

-- 5. Bob, sans structure, ne se rattache pas à celle de Carol.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('14000000-0000-0000-0000-0000000000b2', '24000000-0000-0000-0000-000000000009')$$,
  '42501', null,
  'Bob ne se rattache pas à la structure de Carol'
);

select is(
  public.my_organization_id(),
  null,
  'Bob n''est rattaché à aucune structure'
);

select is(
  (select count(*)::int from public.organization_staff
   where profile_id in ('14000000-0000-0000-0000-0000000000a1', '14000000-0000-0000-0000-0000000000c3')),
  0,
  'Bob ne lit le rattachement de personne'
);

-- 6. Les lignes sont restées intactes après ces tentatives.
reset role;

select is(
  (select organization_id from public.organization_staff
   where profile_id = '14000000-0000-0000-0000-0000000000a1'),
  current_setting('test.alice_org')::uuid,
  'Le rattachement d''Alice n''a pas bougé'
);

select is(
  (select count(*)::int from public.organization_staff
   where profile_id = '14000000-0000-0000-0000-0000000000b2'),
  0,
  'Bob n''a aucun rattachement'
);

select * from finish();
rollback;
