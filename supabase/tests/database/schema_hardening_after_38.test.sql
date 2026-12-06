-- Tests pgTAP du durcissement du schéma métier (ticket #83) :
-- 1. task_belongs_to_care_recipient vérifie que l'appelant est dans le cercle ;
-- 2. le type d'une structure ne peut plus être modifié et is_my_resident exige un EHPAD ;
-- 3. la suppression d'un profil ne supprime ni le planning, ni le journal, ni les inscriptions, ni la fiche de la personne aidée.
-- Lancer : npx supabase test db
begin;
select plan(13);

-- ============================================================================
-- Données du point 1 : la RPC task_belongs_to_care_recipient reste dans le cercle
-- ============================================================================
-- Paul crée Rose et en est le principal, Mia est membre du cercle de Rose.
-- Zoé est principale d'un autre cercle (Jean) et connaît les identifiants de Rose et de la tâche.
insert into auth.users (id, email, raw_user_meta_data) values
  ('83000000-0000-0000-0000-0000000000a1', 'paul-83@example.test', '{"display_name":"Paul"}'),
  ('83000000-0000-0000-0000-0000000000b2', 'mia-83@example.test', '{"display_name":"Mia"}'),
  ('83000000-0000-0000-0000-0000000000d4', 'zoe-83@example.test', '{"display_name":"Zoe"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('43000000-0000-0000-0000-000000000001', 'Rose', '83000000-0000-0000-0000-0000000000a1'),
  ('43000000-0000-0000-0000-000000000002', 'Jean', '83000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('43000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('43000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('43000000-0000-0000-0000-000000000002', '83000000-0000-0000-0000-0000000000d4', 'principal', now());

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('53000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', 'Rendez-vous cardiologue', 'rdv', '83000000-0000-0000-0000-0000000000a1');

set local role authenticated;

-- Test 1 : Zoe est hors du cercle de Rose
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  public.task_belongs_to_care_recipient('53000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001'),
  false,
  'Zoé, hors du cercle de Rose, obtient false pour task_belongs_to_care_recipient'
);

-- Test 2 : Mia est membre du cercle de Rose
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  public.task_belongs_to_care_recipient('53000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001'),
  true,
  'Mia, membre du cercle de Rose, obtient true pour task_belongs_to_care_recipient'
);

-- Test 3 : Paul est créateur de la fiche de Rose
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  public.task_belongs_to_care_recipient('53000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001'),
  true,
  'Paul, créateur de la fiche de Rose, obtient true pour task_belongs_to_care_recipient'
);

-- ============================================================================
-- Données du point 2 : type de structure non modifiable et is_my_resident
-- ============================================================================
reset role;
set local request.jwt.claims = '';

insert into auth.users (id, email, raw_user_meta_data) values
  ('83000000-0000-0000-0000-0000000000c3', 'carol-83@example.test', '{"display_name":"Carol"}'),
  ('83000000-0000-0000-0000-0000000000e7', 'david-83@example.test', '{"display_name":"David"}');

insert into public.organizations (id, name, type, address) values
  ('83000000-0000-0000-0000-0000000000f5', 'Club des Tilleuls', 'association', '12 rue des Tilleuls, Béthune'),
  ('83000000-0000-0000-0000-0000000000e6', 'EHPAD des Sources', 'ehpad', '8 rue des Sources, Béthune');

insert into public.organization_staff (profile_id, organization_id) values
  ('83000000-0000-0000-0000-0000000000c3', '83000000-0000-0000-0000-0000000000f5'),
  ('83000000-0000-0000-0000-0000000000e7', '83000000-0000-0000-0000-0000000000e6');

insert into public.care_recipients (id, full_name, ehpad_id, created_by) values
  ('43000000-0000-0000-0000-000000000003', 'Alphonse', '83000000-0000-0000-0000-0000000000f5', '83000000-0000-0000-0000-0000000000c3'),
  ('43000000-0000-0000-0000-000000000004', 'Bernadette', '83000000-0000-0000-0000-0000000000e6', '83000000-0000-0000-0000-0000000000e7');

set local role authenticated;

-- Carol est membre du personnel de l'association
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

-- Test 4 : le personnel ne peut plus modifier le type de sa structure
select throws_ok(
  $$update public.organizations set type = 'ehpad' where id = '83000000-0000-0000-0000-0000000000f5'$$,
  '42501', null,
  'le personnel ne peut plus modifier le type de sa structure'
);

-- Test 5 : le personnel peut toujours modifier le nom de sa structure
update public.organizations set name = 'Club des Tilleuls bis' where id = '83000000-0000-0000-0000-0000000000f5';

select is(
  (select name from public.organizations where id = '83000000-0000-0000-0000-0000000000f5'),
  'Club des Tilleuls bis',
  'le personnel peut toujours modifier le nom de sa structure'
);

-- Test 6 : une association n'héberge aucun résident pour le journal
select is(
  public.is_my_resident('43000000-0000-0000-0000-000000000003'),
  false,
  'une structure de type association n''héberge aucun résident'
);

-- David est membre du personnel de l'EHPAD
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000e7","role":"authenticated"}';

-- Test 7 : un EHPAD héberge bien son résident
select is(
  public.is_my_resident('43000000-0000-0000-0000-000000000004'),
  true,
  'un EHPAD héberge bien son résident'
);

-- Test 8 : authenticated ne possède pas le privilège de mise à jour sur la colonne type
select is(
  has_column_privilege('authenticated', 'public.organizations', 'type', 'UPDATE'),
  false,
  'le rôle authenticated n''a pas le privilège UPDATE sur organizations.type'
);

-- ============================================================================
-- Données du point 3 : les cascades de suppression deviennent set null
-- ============================================================================
reset role;
set local request.jwt.claims = '';

insert into auth.users (id, email, raw_user_meta_data) values
  ('83000000-0000-0000-0000-0000000000f8', 'frank-83@example.test', '{"display_name":"Frank"}'),
  ('83000000-0000-0000-0000-0000000000a9', 'gina-83@example.test', '{"display_name":"Gina"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('43000000-0000-0000-0000-000000000005', 'Lucie', '83000000-0000-0000-0000-0000000000f8');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('43000000-0000-0000-0000-000000000005', '83000000-0000-0000-0000-0000000000f8', 'principal', now()),
  ('43000000-0000-0000-0000-000000000005', '83000000-0000-0000-0000-0000000000a9', 'membre', now());

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('53000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000005', 'Courses de la semaine', 'course', '83000000-0000-0000-0000-0000000000f8');

insert into public.activities (id, organization_id, title, description, starts_at, ends_at, location, capacity, theme) values
  ('63000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-0000000000e6', 'Atelier poterie', 'Poterie pour tous', now() + interval '3 days', now() + interval '3 days 2 hours', 'Salle d''activités', 10, 'Artisanat');

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('73000000-0000-0000-0000-000000000001', '63000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000005', '83000000-0000-0000-0000-0000000000f8', 'proposee');

insert into public.journal_entries (id, ehpad_id, care_recipient_id, author_id, content) values
  ('83000000-0000-0000-0000-0000000000b1', '83000000-0000-0000-0000-0000000000e6', '43000000-0000-0000-0000-000000000005', '83000000-0000-0000-0000-0000000000f8', 'Visite du matin');

-- Suppression du compte de Frank en superutilisateur
delete from auth.users where id = '83000000-0000-0000-0000-0000000000f8';

-- Test 9 : la tâche existe encore et son created_by est devenu null
select is(
  (select count(*)::int from public.tasks where id = '53000000-0000-0000-0000-000000000002' and created_by is null),
  1,
  'la tâche existe encore et son created_by est null'
);

-- Test 10 : l'entrée de journal existe encore et son author_id est devenu null
select is(
  (select count(*)::int from public.journal_entries where id = '83000000-0000-0000-0000-0000000000b1' and author_id is null),
  1,
  'l''entrée de journal existe encore et son author_id est null'
);

-- Test 11 : l'inscription existe encore et son registered_by est devenu null
select is(
  (select count(*)::int from public.registrations where id = '73000000-0000-0000-0000-000000000001' and registered_by is null),
  1,
  'l''inscription existe encore et son registered_by est null'
);

-- Test 12 : la personne aidée existe encore et son created_by est devenu null
select is(
  (select count(*)::int from public.care_recipients where id = '43000000-0000-0000-0000-000000000005' and created_by is null),
  1,
  'la personne aidée existe encore et son created_by est null'
);

-- Test 13 : Gina, membre du cercle qui reste, lit toujours la fiche de Lucie
set local role authenticated;
set local request.jwt.claims = '{"sub":"83000000-0000-0000-0000-0000000000a9","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients where id = '43000000-0000-0000-0000-000000000005'),
  1,
  'connecté comme Gina, la personne aidée reste accessible au cercle'
);

select * from finish();
rollback;
