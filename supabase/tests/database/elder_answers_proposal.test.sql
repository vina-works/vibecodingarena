-- Tests pgTAP de la réponse de la personne aidée à une proposition d'activité
-- (migration 20261206132000_elder_answers_activity_proposal.sql, AIN-04, #34).
-- Le compte Aîné lié lit les inscriptions de sa fiche et répond à une proposition
-- en attente (statut `proposee`), ce qui déclenche la création de la tâche
-- d'accompagnement pour sa famille.
begin;
select plan(30);

-- 1. Données de test : Paula (aidante principale), Marc (membre du cercle),
-- Oscar (compte extérieur), Éliane (compte Aîné lié), Yvonne (aidante d'un autre cercle).
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'paula-ain04@example.test', '{"display_name":"Paula"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'marc-ain04@example.test', '{"display_name":"Marc"}'),
  ('16000000-0000-0000-0000-0000000000c4', 'oscar-ain04@example.test', '{"display_name":"Oscar"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'eliane-ain04@example.test', '{"display_name":"Eliane"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'yvonne-ain04@example.test', '{"display_name":"Yvonne"}');

-- Organisation et activités
insert into public.organizations (id, name, type, address) values
  ('26000000-0000-0000-0000-000000000001', 'Club des Lilas', 'association', '1 rue des Lilas, Lille');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', 'Atelier poterie', now() + interval '1 day', now() + interval '1 day 2 hours', 'Salle des fêtes', 10, 'poterie'),
  ('36000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000001', 'Gym douce', now() + interval '2 days', now() + interval '2 days 1 hour', 'Gymnase', 15, 'gym'),
  ('36000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000001', 'Sortie musée', now() + interval '3 days', now() + interval '3 days 3 hours', 'Musée', 8, 'culture'),
  ('36000000-0000-0000-0000-000000000004', '26000000-0000-0000-0000-000000000001', 'Jardinage', now() + interval '4 days', now() + interval '4 days 2 hours', 'Parc', 12, 'nature'),
  ('36000000-0000-0000-0000-000000000005', '26000000-0000-0000-0000-000000000001', 'Lecture', now() + interval '5 days', now() + interval '5 days 1 hour', 'Bibliothèque', 6, 'lecture');

-- Personnes aidées
insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('46000000-0000-0000-0000-000000000001', 'Éliane', '16000000-0000-0000-0000-0000000000a1', '16000000-0000-0000-0000-0000000000d4'),
  ('46000000-0000-0000-0000-000000000002', 'Gaston', '16000000-0000-0000-0000-0000000000e5', null);

-- Cercles familiaux
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000e5', 'principal', now());

-- Tâche d'accompagnement existante pour l'inscription 66...02
insert into public.tasks (id, care_recipient_id, title, type, due_at, note, created_by) values
  ('56000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000001', 'Accompagnement : Gym douce', 'accompagnement', now() + interval '2 days', 'Lieu : Gymnase', '16000000-0000-0000-0000-0000000000a1');

-- Inscriptions : 3 pour Éliane (66...01 proposee, 66...02 acceptee, 66...04 proposee), 1 pour Gaston (66...03)
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status, task_id) values
  ('66000000-0000-0000-0000-000000000001', '36000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'proposee', null),
  ('66000000-0000-0000-0000-000000000002', '36000000-0000-0000-0000-000000000002', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'acceptee', '56000000-0000-0000-0000-000000000001'),
  ('66000000-0000-0000-0000-000000000004', '36000000-0000-0000-0000-000000000004', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'proposee', null),
  ('66000000-0000-0000-0000-000000000003', '36000000-0000-0000-0000-000000000003', '46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000e5', 'proposee', null);

-- 2. Connexion d'Éliane (compte Aîné lié)
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  3,
  'Éliane lit ses trois inscriptions'
);

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  0,
  'Éliane ne lit pas celle de Gaston'
);

select is(
  (select a.title from public.registrations r join public.activities a on a.id = r.activity_id where r.id = '66000000-0000-0000-0000-000000000001'),
  'Atelier poterie',
  'Éliane lit le titre de l''activité par jointure'
);

select is(
  (select count(*)::int from public.tasks where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  0,
  'Éliane ne lit toujours aucune tâche'
);

-- 3. Éliane accepte la proposition 66...01
update public.registrations
  set status = 'acceptee'
  where id = '66000000-0000-0000-0000-000000000001';

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'acceptee',
  'Éliane passe 66...01 à acceptee'
);

select ok(
  (select task_id is not null from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'Le task_id est rempli sur l''inscription acceptée'
);

-- 4. Vérification par Paula : statut et tâche d'accompagnement créée
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'acceptee',
  'Paula voit le statut acceptee'
);

select is(
  (select t.type from public.registrations r join public.tasks t on t.id = r.task_id where r.id = '66000000-0000-0000-0000-000000000001'),
  'accompagnement',
  'La tâche créée est de type accompagnement'
);

select is(
  (select t.care_recipient_id from public.registrations r join public.tasks t on t.id = r.task_id where r.id = '66000000-0000-0000-0000-000000000001'),
  '46000000-0000-0000-0000-000000000001'::uuid,
  'La tâche créée vise la bonne personne aidée'
);

select is(
  (select t.created_by from public.registrations r join public.tasks t on t.id = r.task_id where r.id = '66000000-0000-0000-0000-000000000001'),
  '16000000-0000-0000-0000-0000000000d4'::uuid,
  'La tâche créée a pour created_by Éliane, le compte Aîné qui a accepté (décision de Terence, 6 décembre)'
);

-- 5. Éliane ne réécrit pas 66...01 et répond une fois à 66...04 en refusee
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

update public.registrations
  set status = 'refusee'
  where id = '66000000-0000-0000-0000-000000000001';

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'acceptee',
  'Éliane ne réécrit pas 66...01'
);

-- Avant de répondre à 66...04, test qu'Éliane ne peut pas remplir task_id
select throws_ok(
  $$update public.registrations
    set status = 'acceptee', task_id = '56000000-0000-0000-0000-000000000001'
    where id = '66000000-0000-0000-0000-000000000004'$$,
  '42501', null,
  'Éliane ne remplit pas task_id (42501)'
);

update public.registrations
  set status = 'refusee'
  where id = '66000000-0000-0000-0000-000000000004';

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000004'),
  'refusee',
  'Éliane répond une fois à 66...04 en refusee'
);

-- 6. Interdictions pour Éliane : création, suppression, inscription de Gaston
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values ('36000000-0000-0000-0000-000000000003', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000d4', 'proposee')$$,
  '42501', null,
  'Éliane ne crée pas d''inscription (42501)'
);

delete from public.registrations where id = '66000000-0000-0000-0000-000000000001';

select is(
  (select count(*)::int from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  1,
  'Éliane ne supprime pas la sienne (0 ligne)'
);

update public.registrations
  set status = 'acceptee'
  where id = '66000000-0000-0000-0000-000000000003';

select is(
  (select count(*)::int from public.registrations where id = '66000000-0000-0000-0000-000000000003'),
  0,
  'Éliane ne touche pas l''inscription de Gaston (0 ligne)'
);

-- 7. Paula garde son flux complet
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  3,
  'Paula lit les inscriptions d''Éliane'
);

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  0,
  'Paula ne lit pas celle de Gaston'
);

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status)
values ('66000000-0000-0000-0000-000000000005', '36000000-0000-0000-0000-000000000003', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'proposee');

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000005'),
  'proposee',
  'Paula propose une nouvelle activité'
);

update public.registrations
  set status = 'acceptee'
  where id = '66000000-0000-0000-0000-000000000005';

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000005'),
  'acceptee',
  'Paula accepte la nouvelle proposition'
);

select ok(
  (select task_id is not null from public.registrations where id = '66000000-0000-0000-0000-000000000005'),
  'Le trigger crée bien la tâche pour Paula'
);

-- Une proposition encore en attente d'Éliane, pour vérifier qu'un compte hors
-- de son cercle ne peut pas y répondre.
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status)
values ('66000000-0000-0000-0000-000000000006', '36000000-0000-0000-0000-000000000005', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'proposee');

-- 8. Yvonne, Oscar et anon
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

update public.registrations
  set status = 'refusee'
  where id = '66000000-0000-0000-0000-000000000006';

select is(
  (select count(*)::int from public.registrations where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  0,
  'Yvonne ne lit aucune inscription d''Éliane'
);

reset role;
select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'acceptee',
  'Yvonne ne modifie aucune inscription d''Éliane (statut inchangé)'
);

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000006'),
  'proposee',
  'Yvonne ne répond pas à une proposition en attente d''Éliane'
);

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000003'),
  'proposee',
  'L''essai d''Éliane sur l''inscription de Gaston n''a rien changé'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c4","role":"authenticated"}';

select is(
  (select count(*)::int from public.registrations where id in ('66000000-0000-0000-0000-000000000001', '66000000-0000-0000-0000-000000000002', '66000000-0000-0000-0000-000000000004')),
  0,
  'Oscar ne lit aucune inscription d''Éliane'
);

select is(
  (select count(*)::int from public.registrations where id = '66000000-0000-0000-0000-000000000003'),
  0,
  'Oscar ne lit aucune inscription'
);

update public.registrations
  set status = 'acceptee'
  where id = '66000000-0000-0000-0000-000000000006';

reset role;
select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000001'),
  'acceptee',
  'Oscar ne modifie aucune inscription'
);

select is(
  (select status from public.registrations where id = '66000000-0000-0000-0000-000000000006'),
  'proposee',
  'Oscar ne répond pas à une proposition en attente d''Éliane'
);

set local role anon;
select throws_ok(
  $$select * from public.registrations$$,
  '42501', null,
  'anon ne lit rien'
);

select * from finish();
rollback;
