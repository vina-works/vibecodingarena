-- Tests pgTAP de la politique registrations_insert (migration
-- 20261205170000_registration_insert_proposee_only.sql, #66) : une inscription
-- ne se crée qu'au statut `proposee`, sans tâche liée.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les inscriptions de sa propre personne aidée.
begin;
select plan(12);

-- Données posées en superutilisateur : Alice (EHPAD des Peupliers), Bob (cercle de
-- Lucien), Dora (cercle de Marthe, résidente de l'EHPAD d'Alice). En superutilisateur,
-- la structure et le rattachement d'Alice se posent en direct ; un compte, lui, passe
-- par create_organization.
insert into auth.users (id, email, raw_user_meta_data) values
  ('12000000-0000-0000-0000-0000000000a1', 'alice-insc@example.test', '{"display_name":"Alice"}'),
  ('12000000-0000-0000-0000-0000000000b2', 'bob-insc@example.test', '{"display_name":"Bob"}'),
  ('12000000-0000-0000-0000-0000000000d4', 'dora-insc@example.test', '{"display_name":"Dora"}');

insert into public.organizations (id, name, type, address) values
  ('22000000-0000-0000-0000-000000000001', 'EHPAD des Peupliers', 'ehpad', '5 rue des Écoles, Douai');

insert into public.organization_staff (profile_id, organization_id)
  values ('12000000-0000-0000-0000-0000000000a1', '22000000-0000-0000-0000-000000000001');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('32000000-0000-0000-0000-000000000001', '22000000-0000-0000-0000-000000000001', 'Atelier peinture',
   '2027-02-10 14:00:00+01', '2027-02-10 16:00:00+01', 'Salle des fêtes', 15, 'Peinture'),
  ('32000000-0000-0000-0000-000000000002', '22000000-0000-0000-0000-000000000001', 'Belote',
   '2027-02-12 15:00:00+01', '2027-02-12 17:00:00+01', 'Foyer', 20, 'Jeux');

insert into public.care_recipients (id, full_name, created_by, ehpad_id) values
  ('42000000-0000-0000-0000-000000000001', 'Lucien', '12000000-0000-0000-0000-0000000000b2', null),
  ('42000000-0000-0000-0000-000000000002', 'Marthe', '12000000-0000-0000-0000-0000000000d4',
   '22000000-0000-0000-0000-000000000001');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('42000000-0000-0000-0000-000000000001', '12000000-0000-0000-0000-0000000000b2', 'principal', now()),
  ('42000000-0000-0000-0000-000000000002', '12000000-0000-0000-0000-0000000000d4', 'principal', now());

-- Une tâche dans le planning de Lucien, une dans celui de Marthe.
insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('62000000-0000-0000-0000-000000000001', '42000000-0000-0000-0000-000000000001',
   'Accompagner Lucien', 'accompagnement', '12000000-0000-0000-0000-0000000000b2'),
  ('62000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000002',
   'Accompagner Marthe', 'accompagnement', '12000000-0000-0000-0000-0000000000d4');

set local role authenticated;
set local request.jwt.claims = '{"sub":"12000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 1. Bob, membre du cercle, propose une activité à Lucien.
select lives_ok(
  $$insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
    ('52000000-0000-0000-0000-000000000001', '32000000-0000-0000-0000-000000000001',
     '42000000-0000-0000-0000-000000000001', '12000000-0000-0000-0000-0000000000b2', 'proposee')$$,
  'un membre du cercle peut créer une inscription proposee'
);

-- 2. Sans statut envoyé (ce que fait l'app mobile), la valeur par défaut `proposee` passe.
select lives_ok(
  $$insert into public.registrations (id, activity_id, care_recipient_id, registered_by) values
    ('52000000-0000-0000-0000-000000000002', '32000000-0000-0000-0000-000000000002',
     '42000000-0000-0000-0000-000000000001', '12000000-0000-0000-0000-0000000000b2')$$,
  'un membre du cercle peut créer une inscription sans statut, elle naît proposee'
);

-- Les deux essais suivants visent une activité où Lucien n'est pas inscrit :
-- seul le statut ou task_id peut faire échouer l'insert, pas la contrainte unique.
delete from public.registrations where id = '52000000-0000-0000-0000-000000000002';

-- 3. Pas d'inscription née acceptee ou refusee.
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('32000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001',
     '12000000-0000-0000-0000-0000000000b2', 'acceptee')$$,
  '42501', null,
  'un membre du cercle ne peut pas créer une inscription déjà acceptee'
);

select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('32000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001',
     '12000000-0000-0000-0000-0000000000b2', 'refusee')$$,
  '42501', null,
  'un membre du cercle ne peut pas créer une inscription déjà refusee'
);

-- 4. Pas d'inscription née liée à une tâche, même une tâche de son propre proche.
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status, task_id) values
    ('32000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001',
     '12000000-0000-0000-0000-0000000000b2', 'proposee', '62000000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'un membre du cercle ne peut pas créer une inscription liée à une tâche de son proche'
);

select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status, task_id) values
    ('32000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001',
     '12000000-0000-0000-0000-0000000000b2', 'proposee', '62000000-0000-0000-0000-000000000002')$$,
  '42501', null,
  'un membre du cercle ne peut pas créer une inscription liée à la tâche d''une autre personne aidée'
);

-- 5. L'acceptation passe toujours par un update, avec la tâche du proche.
select lives_ok(
  $$update public.registrations
    set status = 'acceptee', task_id = '62000000-0000-0000-0000-000000000001'
    where id = '52000000-0000-0000-0000-000000000001'$$,
  'un membre du cercle peut passer une inscription de proposee à acceptee'
);

select is(
  (select status || ' / ' || task_id::text
   from public.registrations where id = '52000000-0000-0000-0000-000000000001'),
  'acceptee / 62000000-0000-0000-0000-000000000001',
  'l''update a bien passé l''inscription à acceptee, liée à la tâche de Lucien'
);

-- 6. Alice (structure) garde le droit d'inscrire une de ses résidentes à son activité,
--    mais seulement en proposee. Marthe est résidente : seul le statut peut faire
--    échouer le premier insert.
set local request.jwt.claims = '{"sub":"12000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('32000000-0000-0000-0000-000000000001', '42000000-0000-0000-0000-000000000002',
     '12000000-0000-0000-0000-0000000000a1', 'acceptee')$$,
  '42501', null,
  'une structure ne peut pas créer une inscription déjà acceptee'
);

select lives_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('32000000-0000-0000-0000-000000000001', '42000000-0000-0000-0000-000000000002',
     '12000000-0000-0000-0000-0000000000a1', 'proposee')$$,
  'une structure peut toujours proposer son activité à une de ses résidentes'
);

-- 7. Alice ne peut pas inscrire Lucien, qui n'est pas son résident, même en proposee
--    (correctif de sécurité de #38 : sans ce lien, la structure lirait ensuite sa fiche).
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('32000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001',
     '12000000-0000-0000-0000-0000000000a1', 'proposee')$$,
  '42501', null,
  'une structure ne peut pas inscrire une personne aidée qui n''est pas sa résidente'
);

reset role;

-- 8. Bilan pour Marthe : une seule inscription, la proposition d'Alice, sans tâche.
select is(
  (select string_agg(status || ' / ' || coalesce(task_id::text, 'aucune'), ', ')
   from public.registrations where care_recipient_id = '42000000-0000-0000-0000-000000000002'),
  'proposee / aucune',
  'Marthe n''a que la proposition d''Alice, sans tâche liée'
);

select * from finish();
rollback;
