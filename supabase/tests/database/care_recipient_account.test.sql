-- Tests pgTAP du compte Aîné lié (migration
-- 20261205210000_care_recipient_account.sql, #95) : care_recipients.account_id
-- ne s'écrit pas par l'API, le compte lié lit sa seule fiche, et
-- my_care_recipient_id() rend la personne aidée liée au compte connecté.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(40);

-- Paula, aidante principale d'Éliane ; Marc, membre du cercle ; Oscar, compte
-- extérieur ; Éliane, le compte Aîné ; Erin, personnel de l'EHPAD d'Éliane ;
-- Fernand, un compte sans lien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('15000000-0000-0000-0000-0000000000a1', 'paula-aine@example.test', '{"display_name":"Paula"}'),
  ('15000000-0000-0000-0000-0000000000b2', 'marc-aine@example.test', '{"display_name":"Marc"}'),
  ('15000000-0000-0000-0000-0000000000c3', 'oscar-aine@example.test', '{"display_name":"Oscar"}'),
  ('15000000-0000-0000-0000-0000000000d4', 'eliane-aine@example.test', '{"display_name":"Eliane"}'),
  ('15000000-0000-0000-0000-0000000000e5', 'erin-aine@example.test', '{"display_name":"Erin"}'),
  ('15000000-0000-0000-0000-0000000000f6', 'fernand-aine@example.test', '{"display_name":"Fernand"}');

-- En superutilisateur : l'EHPAD d'Erin, la fiche d'Éliane et son cercle, la
-- fiche de Gaston créée par Oscar.
insert into public.organizations (id, name, type, address) values
  ('25000000-0000-0000-0000-000000000001', 'EHPAD des Saules', 'ehpad', '3 rue des Saules, Arras');
insert into public.organization_staff (profile_id, organization_id) values
  ('15000000-0000-0000-0000-0000000000e5', '25000000-0000-0000-0000-000000000001');

insert into public.care_recipients (id, full_name, ehpad_id, created_by) values
  ('45000000-0000-0000-0000-000000000001', 'Éliane', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-0000000000a1'),
  ('45000000-0000-0000-0000-000000000002', 'Gaston', null, '15000000-0000-0000-0000-0000000000c3');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('45000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('45000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-0000000000b2', 'membre', now());

-- Une tâche et une inscription d'Éliane, que le cercle voit et pas son compte.
insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('55000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000001', 'Rendez-vous médecin', 'rdv', '15000000-0000-0000-0000-0000000000a1');
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('35000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', 'Atelier mémoire',
   now() + interval '1 day', now() + interval '1 day 1 hour', 'Salle commune', 10, 'mémoire');
insert into public.registrations (activity_id, care_recipient_id, registered_by) values
  ('35000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-0000000000a1');

-- 1. Le schéma et les droits de colonne.
select has_column(
  'public', 'care_recipients', 'account_id',
  'care_recipients a une colonne account_id'
);

select col_is_unique(
  'public', 'care_recipients', array['account_id'],
  'Un compte est lié à une personne aidée au plus'
);

select fk_ok(
  'public', 'care_recipients', 'account_id',
  'public', 'profiles', 'id',
  'account_id renvoie à un profil'
);

select ok(
  not has_column_privilege('authenticated', 'public.care_recipients', 'account_id', 'INSERT'),
  'Un compte connecté n''a pas le droit d''insérer account_id'
);

select ok(
  not has_column_privilege('authenticated', 'public.care_recipients', 'account_id', 'UPDATE'),
  'Un compte connecté n''a pas le droit de modifier account_id'
);

select ok(
  has_column_privilege('authenticated', 'public.care_recipients', 'full_name', 'INSERT'),
  'Un compte connecté garde le droit d''insérer full_name'
);

-- 2. La fonction serveur, simulée en superutilisateur, lie Éliane à son compte.
select lives_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000d4'
    where id = '45000000-0000-0000-0000-000000000001'$$,
  'Un superutilisateur remplit account_id'
);

select is(
  (select account_id from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  '15000000-0000-0000-0000-0000000000d4'::uuid,
  'La fiche d''Éliane est liée à son compte'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000d4'
    where id = '45000000-0000-0000-0000-000000000002'$$,
  '23505', null,
  'Le compte d''Éliane ne se lie pas à une seconde personne aidée'
);

-- 3. Un visiteur anonyme n'appelle pas la fonction.
set local role anon;
select throws_ok(
  $$select public.my_care_recipient_id()$$,
  '42501', null,
  'anon n''appelle pas my_care_recipient_id()'
);

-- 4. Paula, aidante principale : elle ne lie ni ne délie, mais garde ses droits.
-- Les tests d'update d'account_id gardent le critère contre un futur grant
-- update plus large : l'update n'a jamais couvert cette colonne. La preuve que
-- la migration ferme l'écriture vient des tests d'insert.
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, account_id)
    values ('Hugo', '15000000-0000-0000-0000-0000000000a1', '15000000-0000-0000-0000-0000000000f6')$$,
  '42501', null,
  'Paula ne crée pas une personne aidée déjà liée à un compte'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000f6'
    where id = '45000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne change pas le compte lié à Éliane'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = null
    where id = '45000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne délie pas le compte d''Éliane'
);

-- La forme d'un upsert PostgREST : le on conflict demande le droit d'update.
select throws_ok(
  $$insert into public.care_recipients (id, full_name, created_by)
    values ('45000000-0000-0000-0000-000000000001', 'Éliane', '15000000-0000-0000-0000-0000000000a1')
    on conflict (id) do update set account_id = '15000000-0000-0000-0000-0000000000f6'$$,
  '42501', null,
  'Paula ne change pas le compte lié à Éliane par un upsert'
);

select is(
  (select count(*)::int from public.tasks where id = '55000000-0000-0000-0000-000000000001'),
  1,
  'Paula lit la tâche d''Éliane'
);

select lives_ok(
  $$insert into public.care_recipients (id, full_name, created_by)
    values ('45000000-0000-0000-0000-000000000003', 'Hugo', '15000000-0000-0000-0000-0000000000a1')$$,
  'Paula crée toujours une personne aidée sans account_id'
);

select lives_ok(
  $$update public.care_recipients
    set full_name = 'Éliane Martin'
    where id = '45000000-0000-0000-0000-000000000001'$$,
  'Paula modifie toujours le nom d''Éliane'
);

select is(
  (select full_name from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  'Éliane Martin',
  'Paula lit toujours la fiche d''Éliane, avec le nom modifié'
);

select is(
  public.my_care_recipient_id(),
  null,
  'Paula n''a pas de personne aidée liée à son compte'
);

-- 5. Marc, membre du cercle : il ne se lie pas à Éliane.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select throws_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000b2'
    where id = '45000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Marc ne se lie pas à la fiche d''Éliane'
);

select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, account_id)
    values ('Irène', '15000000-0000-0000-0000-0000000000b2', '15000000-0000-0000-0000-0000000000b2')$$,
  '42501', null,
  'Marc ne crée pas une personne aidée liée à son compte'
);

select is(
  (select count(*)::int from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  1,
  'Marc lit toujours la fiche d''Éliane'
);

-- 6. Oscar, compte extérieur : il ne se lie à aucune fiche, même la sienne.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, account_id)
    values ('Jules', '15000000-0000-0000-0000-0000000000c3', '15000000-0000-0000-0000-0000000000c3')$$,
  '42501', null,
  'Oscar ne crée pas une personne aidée liée à son compte'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000c3'
    where id = '45000000-0000-0000-0000-000000000002'$$,
  '42501', null,
  'Oscar ne se lie pas à la fiche de Gaston, qu''il a créée'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = '15000000-0000-0000-0000-0000000000c3'
    where id = '45000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Oscar ne se lie pas à la fiche d''Éliane'
);

select is(
  (select count(*)::int from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  0,
  'Oscar ne lit pas la fiche d''Éliane'
);

select is(
  public.my_care_recipient_id(),
  null,
  'Oscar n''a pas de personne aidée liée à son compte'
);

-- 7. Éliane, compte lié : elle lit sa fiche et aucune autre.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  public.my_care_recipient_id(),
  '45000000-0000-0000-0000-000000000001'::uuid,
  'my_care_recipient_id() rend la fiche d''Éliane'
);

select is(
  (select full_name from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  'Éliane Martin',
  'Éliane lit sa propre fiche'
);

select is(
  (select count(*)::int from public.care_recipients
   where id in ('45000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000003')),
  0,
  'Éliane ne lit aucune autre fiche'
);

select is(
  (select count(*)::int from public.tasks where care_recipient_id = '45000000-0000-0000-0000-000000000001'),
  0,
  'Éliane ne lit pas les tâches de son cercle'
);

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '45000000-0000-0000-0000-000000000001'),
  1,
  'Éliane lit l''inscription de sa propre fiche (AIN-04)'
);

select throws_ok(
  $$update public.care_recipients
    set account_id = null
    where id = '45000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Éliane ne délie pas son compte'
);

-- Elle n'est pas dans le cercle : la politique d'update ne lui laisse aucune
-- ligne. Le nom est relu en superutilisateur, à la section 10.
update public.care_recipients
  set full_name = 'Autre nom'
  where id = '45000000-0000-0000-0000-000000000001';

-- 8. Erin, personnel de l'EHPAD : elle lit toujours la fiche de sa résidente.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  1,
  'Erin lit toujours la fiche d''Éliane, sa résidente'
);

select is(
  public.my_care_recipient_id(),
  null,
  'Erin n''a pas de personne aidée liée à son compte'
);

-- 9. Fernand, compte sans lien : rien.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000f6","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients
   where id in ('45000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000003')),
  0,
  'Fernand ne lit aucune fiche'
);

-- 10. Après ces tentatives, en superutilisateur.
reset role;

select is(
  (select account_id from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  '15000000-0000-0000-0000-0000000000d4'::uuid,
  'Le lien d''Éliane n''a pas bougé'
);

select is(
  (select full_name from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  'Éliane Martin',
  'Éliane n''a pas modifié sa fiche'
);

select is(
  (select count(*)::int from public.care_recipients
   where id in ('45000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000003')
     and account_id is not null),
  0,
  'Gaston et Hugo n''ont aucun compte lié'
);

-- Le compte supprimé, la fiche reste et perd son lien.
delete from auth.users where id = '15000000-0000-0000-0000-0000000000d4';

select is(
  (select account_id from public.care_recipients where id = '45000000-0000-0000-0000-000000000001'),
  null,
  'Sans compte, la fiche d''Éliane reste, sans lien'
);

select * from finish();
rollback;
