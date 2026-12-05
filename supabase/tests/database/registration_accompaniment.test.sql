-- Tests pgTAP du trigger qui crée la tâche `accompagnement` d'une inscription
-- acceptée (migration 20261205160000_registration_creates_accompaniment_task.sql).
-- Lancer : npx supabase test db
-- Chaque test compte les tâches de sa propre personne aidée, jamais toute la table.
begin;
select plan(17);

-- Données posées en superutilisateur : Alice (EHPAD des Tilleuls), Bob (cercle de
-- Lucienne et de Marcel, résident de l'EHPAD d'Alice), Carol (tiers). En
-- superutilisateur, la structure et le rattachement d'Alice se posent en direct ;
-- un compte, lui, passe par create_organization.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11000000-0000-0000-0000-0000000000a1', 'alice-accomp@example.test', '{"display_name":"Alice"}'),
  ('11000000-0000-0000-0000-0000000000b2', 'bob-accomp@example.test', '{"display_name":"Bob"}'),
  ('11000000-0000-0000-0000-0000000000c3', 'carol-accomp@example.test', '{"display_name":"Carol"}');

insert into public.organizations (id, name, type, address) values
  ('21000000-0000-0000-0000-000000000001', 'EHPAD des Tilleuls', 'ehpad', '3 place du Marché, Arras');

insert into public.organization_staff (profile_id, organization_id)
  values ('11000000-0000-0000-0000-0000000000a1', '21000000-0000-0000-0000-000000000001');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('31000000-0000-0000-0000-000000000001', '21000000-0000-0000-0000-000000000001', 'Atelier chant',
   '2027-01-10 14:00:00+01', '2027-01-10 16:00:00+01', 'Salle polyvalente', 15, 'Chant'),
  ('31000000-0000-0000-0000-000000000002', '21000000-0000-0000-0000-000000000001', 'Loto',
   '2027-01-12 15:00:00+01', '2027-01-12 17:00:00+01', 'Foyer', 30, 'Jeux'),
  ('31000000-0000-0000-0000-000000000003', '21000000-0000-0000-0000-000000000001', 'Promenade',
   '2027-01-14 10:00:00+01', '2027-01-14 11:00:00+01', 'Parc du château', 10, 'Nature'),
  ('31000000-0000-0000-0000-000000000004', '21000000-0000-0000-0000-000000000001', 'Gym douce',
   '2027-01-16 10:00:00+01', '2027-01-16 11:00:00+01', 'Gymnase', 12, 'Sport'),
  ('31000000-0000-0000-0000-000000000005', '21000000-0000-0000-0000-000000000001', 'Concert',
   '2027-01-18 18:00:00+01', '2027-01-18 20:00:00+01', 'Auditorium', 50, 'Musique');

insert into public.care_recipients (id, full_name, created_by, ehpad_id) values
  ('41000000-0000-0000-0000-000000000001', 'Lucienne', '11000000-0000-0000-0000-0000000000b2', null),
  ('41000000-0000-0000-0000-000000000002', 'Marcel', '11000000-0000-0000-0000-0000000000b2',
   '21000000-0000-0000-0000-000000000001');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000b2', 'principal', now()),
  ('41000000-0000-0000-0000-000000000002', '11000000-0000-0000-0000-0000000000b2', 'principal', now());

-- 1. La fonction n'est appelable que par le trigger.
select ok(
  not has_function_privilege('authenticated', 'public.create_accompaniment_task()', 'execute')
  and not has_function_privilege('anon', 'public.create_accompaniment_task()', 'execute'),
  'ni authenticated ni anon ne peuvent exécuter create_accompaniment_task'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select throws_ok(
  $$select public.create_accompaniment_task()$$,
  '42501', null,
  'Bob ne peut pas appeler create_accompaniment_task directement'
);

-- 2. Bob propose l'atelier chant à Lucienne, puis elle accepte.
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('51000000-0000-0000-0000-000000000001', '31000000-0000-0000-0000-000000000001',
   '41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000b2', 'proposee');

update public.registrations
  set status = 'acceptee'
  where id = '51000000-0000-0000-0000-000000000001';

select ok(
  (select task_id is not null from public.registrations where id = '51000000-0000-0000-0000-000000000001'),
  'accepter l''inscription la lie à une tâche par task_id'
);

select results_eq(
  $$select t.type, t.care_recipient_id, t.title, t.due_at, t.note, t.status, t.assigned_to, t.created_by
    from public.tasks t
    join public.registrations r on r.task_id = t.id
    where r.id = '51000000-0000-0000-0000-000000000001'$$,
  $$values (
    'accompagnement'::text,
    '41000000-0000-0000-0000-000000000001'::uuid,
    'Accompagnement : Atelier chant'::text,
    '2027-01-10 14:00:00+01'::timestamptz,
    'Lieu : Salle polyvalente'::text,
    'a_faire'::text,
    null::uuid,
    '11000000-0000-0000-0000-0000000000b2'::uuid
  )$$,
  'la tâche est un accompagnement de Lucienne, au titre et à l''heure de l''activité, sans responsable, créé par le membre qui accepte'
);

-- 3. Une inscription refusée ne crée aucune tâche : seule l'acceptation de l'atelier chant en a créé une.
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('51000000-0000-0000-0000-000000000002', '31000000-0000-0000-0000-000000000002',
   '41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000b2', 'proposee');

update public.registrations
  set status = 'refusee'
  where id = '51000000-0000-0000-0000-000000000002';

select is(
  (select coalesce(r.task_id::text, 'aucune') || ' / ' || (
     select count(*) from public.tasks
     where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'
   )
   from public.registrations r where r.id = '51000000-0000-0000-0000-000000000002'),
  'aucune / 1',
  'refuser l''inscription ne crée aucune tâche'
);

-- 4. Ré-accepter une inscription qui a déjà sa tâche ne crée pas de doublon.
create temporary table first_task as
  select task_id from public.registrations where id = '51000000-0000-0000-0000-000000000001';

update public.registrations
  set status = 'refusee'
  where id = '51000000-0000-0000-0000-000000000001';
update public.registrations
  set status = 'acceptee'
  where id = '51000000-0000-0000-0000-000000000001';

select ok(
  (select r.task_id is not null and r.task_id = f.task_id
   from public.registrations r, first_task f
   where r.id = '51000000-0000-0000-0000-000000000001'),
  'ré-accepter garde la même tâche'
);

select is(
  (select count(*)::int from public.tasks
   where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'),
  1,
  'ré-accepter ne crée pas de seconde tâche'
);

-- Accepter une inscription déjà acceptée (update sans changement) ne crée rien non plus.
update public.registrations
  set status = 'acceptee'
  where id = '51000000-0000-0000-0000-000000000001';

select is(
  (select count(*)::int from public.tasks
   where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'),
  1,
  'un update acceptee -> acceptee ne crée pas de seconde tâche'
);

-- 5. Carol, hors du cercle, ne peut pas accepter à la place de Lucienne : ni statut changé, ni tâche.
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('51000000-0000-0000-0000-000000000003', '31000000-0000-0000-0000-000000000003',
   '41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000b2', 'proposee');

set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

update public.registrations
  set status = 'acceptee'
  where id = '51000000-0000-0000-0000-000000000003';

reset role;

select is(
  (select r.status || ' / ' || coalesce(r.task_id::text, 'aucune') || ' / ' || (
     select count(*) from public.tasks
     where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'
   )
   from public.registrations r where r.id = '51000000-0000-0000-0000-000000000003'),
  'proposee / aucune / 1',
  'un compte hors du cercle ne passe pas l''inscription à acceptee et ne crée aucune tâche'
);

-- 6. Alice (structure) n'a aucun lien avec Lucienne : depuis #38, elle ne peut pas
--    l'inscrire, et aucune tâche n'apparaît dans le planning de la famille.
set local role authenticated;
set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
    ('51000000-0000-0000-0000-000000000004', '31000000-0000-0000-0000-000000000004',
     '41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000a1', 'acceptee')$$,
  '42501', null,
  'une structure ne peut pas inscrire une personne aidée qui n''est pas sa résidente'
);

reset role;

select is(
  (select count(*)::int from public.tasks
   where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'),
  1,
  'une structure hors du cercle ne crée pas de tâche dans le planning de la famille'
);

-- 6 bis. Alice inscrit Marcel, son résident. Une inscription qu'elle crée déjà
--    acceptee est refusée (#66) ou acceptée sans effet : le trigger ne crée de
--    tâche que pour un membre du cercle. Dans les deux cas, aucune tâche.
set local role authenticated;
set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

do $$
begin
  insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
    ('31000000-0000-0000-0000-000000000005', '41000000-0000-0000-0000-000000000002',
     '11000000-0000-0000-0000-0000000000a1', 'acceptee');
exception when insufficient_privilege then
  null;
end;
$$;

reset role;

select is(
  (select count(*)::int from public.tasks where care_recipient_id = '41000000-0000-0000-0000-000000000002'),
  0,
  'une structure qui inscrit son résident déjà acceptee ne crée aucune tâche'
);

-- Alice propose la gym douce à Marcel : la proposition ne crée pas de tâche.
set local role authenticated;
set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
    ('51000000-0000-0000-0000-000000000006', '31000000-0000-0000-0000-000000000004',
     '41000000-0000-0000-0000-000000000002', '11000000-0000-0000-0000-0000000000a1', 'proposee')$$,
  'une structure peut proposer son activité à son résident'
);

-- Bob, du cercle de Marcel, accepte : la tâche naît dans le planning de Marcel.
set local request.jwt.claims = '{"sub":"11000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

update public.registrations
  set status = 'acceptee'
  where id = '51000000-0000-0000-0000-000000000006';

reset role;

select results_eq(
  $$select t.type, t.care_recipient_id, t.title, t.due_at, t.created_by
    from public.tasks t
    join public.registrations r on r.task_id = t.id
    where r.id = '51000000-0000-0000-0000-000000000006'$$,
  $$values (
    'accompagnement'::text,
    '41000000-0000-0000-0000-000000000002'::uuid,
    'Accompagnement : Gym douce'::text,
    '2027-01-16 10:00:00+01'::timestamptz,
    '11000000-0000-0000-0000-0000000000b2'::uuid
  )$$,
  'la proposition d''une structure acceptée par le cercle crée la tâche, au nom du membre qui accepte'
);

select is(
  (select count(*)::int from public.tasks where care_recipient_id = '41000000-0000-0000-0000-000000000002'),
  1,
  'Marcel a une seule tâche : celle de la gym douce acceptée'
);

-- 7. Un appel serveur sans compte (seed, clé service) qui crée une inscription acceptée crée la tâche.
set local request.jwt.claims = '';

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('51000000-0000-0000-0000-000000000005', '31000000-0000-0000-0000-000000000005',
   '41000000-0000-0000-0000-000000000001', '11000000-0000-0000-0000-0000000000b2', 'acceptee');

select results_eq(
  $$select t.title, t.due_at, t.created_by
    from public.tasks t
    join public.registrations r on r.task_id = t.id
    where r.id = '51000000-0000-0000-0000-000000000005'$$,
  $$values (
    'Accompagnement : Concert'::text,
    '2027-01-18 18:00:00+01'::timestamptz,
    '11000000-0000-0000-0000-0000000000b2'::uuid
  )$$,
  'une inscription créée déjà acceptée par le serveur reçoit sa tâche'
);

select is(
  (select count(*)::int from public.tasks
   where care_recipient_id = '41000000-0000-0000-0000-000000000001' and type = 'accompagnement'),
  2,
  'Lucienne a en tout deux tâches accompagnement : atelier chant et concert'
);

select * from finish();
rollback;
