-- Tests de sécurité pgTAP pour les tables métier (organizations, care_recipients,
-- circle_members, tasks, activities, registrations, journal_entries).
-- Lancer : npx supabase test db
begin;
select plan(49);

-- Alice (association), Bob (famille de Simone), Carol (tiers), Dave (autre association),
-- Erin (staff d'une EHPAD), Dina (membre du cercle de Simone).
insert into auth.users (id, email, raw_user_meta_data) values
  ('10000000-0000-0000-0000-0000000000a1', 'alice-asso@example.test', '{"display_name":"Alice"}'),
  ('10000000-0000-0000-0000-0000000000b2', 'bob-famille@example.test', '{"display_name":"Bob"}'),
  ('10000000-0000-0000-0000-0000000000c3', 'carol-tiers@example.test', '{"display_name":"Carol"}'),
  ('10000000-0000-0000-0000-0000000000d4', 'dave-asso@example.test', '{"display_name":"Dave"}'),
  ('10000000-0000-0000-0000-0000000000e5', 'erin-ehpad@example.test', '{"display_name":"Erin"}'),
  ('10000000-0000-0000-0000-0000000000f6', 'dina-famille@example.test', '{"display_name":"Dina"}');

-- 1. Visiteur anonyme : refus sur toutes les tables métier.
set local role anon;
select throws_ok(
  $$select * from public.organizations$$,
  '42501', null,
  'anon ne lit pas organizations'
);
select throws_ok(
  $$select * from public.activities$$,
  '42501', null,
  'anon ne lit pas activities'
);
select throws_ok(
  $$select * from public.care_recipients$$,
  '42501', null,
  'anon ne lit pas care_recipients'
);
select throws_ok(
  $$select * from public.registrations$$,
  '42501', null,
  'anon ne lit pas registrations'
);
select throws_ok(
  $$select public.create_organization('Club anonyme', 'association', '1 rue A, Lille')$$,
  '42501', null,
  'anon ne crée pas de structure'
);

-- 2. Alice crée son association par create_organization, qui l'y rattache.
--    L'id de la structure est gardé dans un réglage de la transaction.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

do $$
begin
  perform set_config(
    'test.alice_org',
    public.create_organization('Club des Lilas', 'association', '12 rue Nationale, Lille')::text,
    true
  );
end
$$;

select is(
  public.my_organization_id(),
  current_setting('test.alice_org')::uuid,
  'Alice est rattachée à la structure qu''elle vient de créer'
);

select throws_ok(
  $$select public.create_organization('Club bis', 'association', '13 rue Nationale, Lille')$$,
  '42501', null,
  'Alice ne crée pas une seconde structure'
);

select lives_ok(
  $$insert into public.activities (id, organization_id, title, description, starts_at, ends_at, location, capacity, theme)
    values (
      '30000000-0000-0000-0000-000000000001',
      current_setting('test.alice_org')::uuid,
      'Atelier chant',
      'Chorale conviviale',
      now() + interval '2 days',
      now() + interval '2 days 2 hours',
      'Salle polyvalente',
      15,
      'Chant'
    )$$,
  'Alice peut publier une activité pour son association'
);

-- 3. Bob ne peut ni rattacher son profil à l'association d'Alice, ni modifier son activité.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('10000000-0000-0000-0000-0000000000b2', current_setting('test.alice_org')::uuid)$$,
  '42501', null,
  'Bob ne peut pas se rattacher à la structure d''Alice en écrivant organization_staff'
);

select throws_ok(
  $$insert into public.organizations (name, type, address)
    values ('Club de Bob', 'association', '4 rue B, Lille')$$,
  '42501', null,
  'Bob ne crée pas de structure en direct, sans create_organization'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme)
    values (
      current_setting('test.alice_org')::uuid,
      'Fausse activité',
      now() + interval '3 days',
      now() + interval '3 days 1 hour',
      'Rue A',
      10,
      'Jeux'
    )$$,
  '42501', null,
  'Bob ne peut pas publier une activité au nom de la structure d''Alice'
);

update public.activities
  set photos = array['https://example.test/hack.png']
  where id = '30000000-0000-0000-0000-000000000001';

select is(
  (select cardinality(photos)::int from public.activities where id = '30000000-0000-0000-0000-000000000001'),
  0,
  'Bob ne peut pas ajouter de photo sur l''activité d''Alice'
);

-- 4. Bob crée la personne aidée Simone (avec RETURNING, comme PostgREST) et son cercle, puis propose l'activité.
select lives_ok(
  $$insert into public.care_recipients (id, full_name, created_by) values
    ('40000000-0000-0000-0000-000000000001', 'Simone', '10000000-0000-0000-0000-0000000000b2')
    returning id$$,
  'Bob peut créer une personne aidée et lire le retour RETURNING'
);

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-0000000000b2', 'principal', now());

select lives_ok(
  $$insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status)
    values (
      '50000000-0000-0000-0000-000000000001',
      '30000000-0000-0000-0000-000000000001',
      '40000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-0000000000b2',
      'proposee'
    )$$,
  'Bob peut proposer l''activité à Simone'
);

-- Simone accepte : Bob crée la tâche d'accompagnement et met à jour l'inscription.
insert into public.tasks (id, care_recipient_id, title, type, due_at, status, source, created_by) values
  ('60000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'Accompagner : Atelier chant', 'accompagnement', now() + interval '2 days', 'a_faire', 'manuel', '10000000-0000-0000-0000-0000000000b2');

select lives_ok(
  $$update public.registrations
    set status = 'acceptee',
        task_id = '60000000-0000-0000-0000-000000000001'
    where id = '50000000-0000-0000-0000-000000000001'$$,
  'Bob peut passer la proposition à acceptee et lier la tâche accompagnement'
);

-- 5. Alice (association) voit l'inscription de Simone et son nom, mais pas les autres tâches privées de Simone.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.registrations where activity_id = '30000000-0000-0000-0000-000000000001'),
  1,
  'Alice voit les inscrits à son activité'
);

-- Le nom seul, par la fonction : la fiche reste fermée à la structure (#84).
select is(
  (select full_name from public.registered_care_recipient_names('30000000-0000-0000-0000-000000000001')
   where care_recipient_id = '40000000-0000-0000-0000-000000000001'),
  'Simone',
  'Alice voit le nom du proche inscrit à son activité'
);

select is(
  (select count(*)::int from public.tasks where id = '60000000-0000-0000-0000-000000000001'),
  0,
  'Alice ne voit pas les tâches du cercle familial'
);

select lives_ok(
  $$update public.activities
    set photos = array['https://example.test/atelier1.jpg']
    where id = '30000000-0000-0000-0000-000000000001'$$,
  'Alice peut ajouter une photo sur son activité'
);

-- 6. Carol (tiers hors cercle et hors structure) ne voit ni Simone, ni ses tâches, ni son inscription.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients where id = '40000000-0000-0000-0000-000000000001'),
  0,
  'Carol ne voit pas la personne aidée d''un autre cercle'
);

select is(
  (select count(*)::int from public.tasks where id = '60000000-0000-0000-0000-000000000001'),
  0,
  'Carol ne voit pas les tâches d''un autre cercle'
);

select is(
  (select count(*)::int from public.registrations where id = '50000000-0000-0000-0000-000000000001'),
  0,
  'Carol ne voit pas les inscriptions d''un autre cercle'
);

-- 7. Attaques relevées en revue de #38 : chaque tentative doit être refusée.
--    Les données sont posées en superutilisateur, pour ne dépendre d'aucun droit testé.
reset role;

-- Une EHPAD sans staff qui héberge René, l'association de Dave, l'EHPAD d'Erin.
insert into public.organizations (id, name, type, address) values
  ('20000000-0000-0000-0000-000000000002', 'EHPAD des Tilleuls', 'ehpad', '1 rue des Tilleuls, Lens'),
  ('20000000-0000-0000-0000-000000000003', 'Club des Saules', 'association', '2 rue des Saules, Lens'),
  ('20000000-0000-0000-0000-000000000004', 'EHPAD des Ormes', 'ehpad', '3 rue des Ormes, Lens');

insert into public.organization_staff (profile_id, organization_id) values
  ('10000000-0000-0000-0000-0000000000d4', '20000000-0000-0000-0000-000000000003'),
  ('10000000-0000-0000-0000-0000000000e5', '20000000-0000-0000-0000-000000000004');

insert into public.care_recipients (id, full_name, ehpad_id, created_by) values
  ('40000000-0000-0000-0000-000000000002', 'René', '20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-0000000000b2');

-- Paul, résident de l'EHPAD d'Erin, pour les usages légitimes de la section 8.
insert into public.care_recipients (id, full_name, ehpad_id, created_by) values
  ('40000000-0000-0000-0000-000000000003', 'Paul', '20000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-0000000000f6');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('30000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000003', 'Loto',
   now() + interval '4 days', now() + interval '4 days 2 hours', 'Foyer', 20, 'Jeux'),
  ('30000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000004', 'Gym douce',
   now() + interval '5 days', now() + interval '5 days 1 hour', 'Salle commune', 12, 'Sport');

-- Dina rejoint le cercle de Simone, avec un nom complet et un téléphone.
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-0000000000f6', 'membre', now());

update public.profiles set full_name = 'Dina Martin', phone = '0600000001'
  where id = '10000000-0000-0000-0000-0000000000f6';
update public.profiles set phone = '0600000002'
  where id = '10000000-0000-0000-0000-0000000000b2';

set local role authenticated;

-- 7.1 Carol se rattache à l'EHPAD sans staff pour lire ses résidents.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('10000000-0000-0000-0000-0000000000c3', '20000000-0000-0000-0000-000000000002')$$,
  '42501', null,
  'Carol ne peut pas se rattacher à une EHPAD qui n''a pas encore de staff'
);

select is(
  (select count(*)::int from public.care_recipients where id = '40000000-0000-0000-0000-000000000002'),
  0,
  'Carol ne lit pas les résidents de cette EHPAD'
);

-- 7.2 Dave inscrit Simone, qui ne lui est pas liée, pour lire sa fiche.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values (
      '30000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-0000000000d4',
      'proposee'
    )$$,
  '42501', null,
  'Dave ne peut pas inscrire à son activité une personne aidée qui ne lui est pas liée'
);

-- Ni la fiche, ni le nom par la fonction (#84) : la fiche est fermée à toute structure.
select is(
  (select count(*)::int from public.care_recipients where id = '40000000-0000-0000-0000-000000000001')
  + (select count(*)::int from public.registered_care_recipient_names()
     where care_recipient_id = '40000000-0000-0000-0000-000000000001'),
  0,
  'Dave ne lit ni la fiche ni le nom de Simone'
);

-- 7.3 Erin publie dans le journal de Simone, qui n'est pas chez elle.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select throws_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, content)
    values (
      '20000000-0000-0000-0000-000000000004',
      '40000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-0000000000e5',
      'Simone a bien mangé.'
    )$$,
  '42501', null,
  'Erin ne peut pas écrire dans le journal d''une personne aidée hébergée ailleurs'
);

set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select count(*)::int from public.journal_entries where care_recipient_id = '40000000-0000-0000-0000-000000000001'),
  0,
  'Bob ne voit aucune nouvelle d''une EHPAD qui n''héberge pas Simone'
);

-- 7.4 Bob lit le pseudo de Dina, membre du même cercle, mais pas son téléphone.
select is(
  (select display_name from public.profiles where id = '10000000-0000-0000-0000-0000000000f6'),
  'Dina',
  'Bob lit le pseudo de Dina, membre du même cercle'
);

select throws_ok(
  $$select phone from public.profiles where id = '10000000-0000-0000-0000-0000000000f6'$$,
  '42501', null,
  'Bob ne lit pas le téléphone de Dina'
);

set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  (select count(*)::int from public.profiles where id = '10000000-0000-0000-0000-0000000000f6'),
  0,
  'Carol, hors du cercle, ne lit pas le profil de Dina'
);

-- 7.5 Carol ajoute Dina à un cercle à elle pour lire son profil. Depuis #158,
--     elle ne crée plus de ligne en attente : on invite par lien. Une ligne en
--     attente d'avant #158 reste, et personne ne la marque acceptée par l'API.
insert into public.care_recipients (id, full_name, created_by) values
  ('40000000-0000-0000-0000-000000000004', 'Leurre', '10000000-0000-0000-0000-0000000000c3');

select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
    values ('40000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-0000000000f6', 'membre', now())$$,
  '42501', null,
  'Carol ne peut pas ajouter Dina à son cercle comme si Dina avait accepté'
);

select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('40000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-0000000000f6', 'membre')$$,
  '42501', null,
  'Carol ne crée plus de ligne en attente pour Dina dans son cercle'
);

-- Une ligne en attente d'avant #158, posée en superutilisateur.
reset role;
insert into public.circle_members (care_recipient_id, profile_id, role) values
  ('40000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-0000000000f6', 'membre');
set local role authenticated;

select throws_ok(
  $$update public.circle_members set joined_at = now()
    where care_recipient_id = '40000000-0000-0000-0000-000000000004'
      and profile_id = '10000000-0000-0000-0000-0000000000f6'$$,
  '42501', null,
  'Carol ne peut pas accepter l''invitation à la place de Dina'
);

select is(
  (select count(*)::int from public.profiles where id = '10000000-0000-0000-0000-0000000000f6'),
  0,
  'Carol ne lit toujours pas le profil de Dina, invitée sans avoir accepté'
);

-- 8. Les usages légitimes restent ouverts.

-- 8.1 Erin inscrit Paul, son résident, à l'activité de son EHPAD, puis écrit dans son journal.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select lives_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values (
      '30000000-0000-0000-0000-000000000003',
      '40000000-0000-0000-0000-000000000003',
      '10000000-0000-0000-0000-0000000000e5',
      'proposee'
    )$$,
  'Erin peut inscrire son résident à l''activité de son EHPAD'
);

select lives_ok(
  $$insert into public.journal_entries (id, ehpad_id, care_recipient_id, author_id, content)
    values (
      '70000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000004',
      '40000000-0000-0000-0000-000000000003',
      '10000000-0000-0000-0000-0000000000e5',
      'Paul a chanté avec la chorale.'
    )$$,
  'Erin peut écrire dans le journal de son résident'
);

-- 8.2 Paul quitte l'EHPAD : Erin ne réécrit plus sa nouvelle.
reset role;
update public.care_recipients set ehpad_id = null
  where id = '40000000-0000-0000-0000-000000000003';
set local role authenticated;

update public.journal_entries set content = 'Texte réécrit.'
  where id = '70000000-0000-0000-0000-000000000001';

reset role;
select is(
  (select content from public.journal_entries where id = '70000000-0000-0000-0000-000000000001'),
  'Paul a chanté avec la chorale.',
  'Erin ne modifie plus le journal d''un résident parti de son EHPAD'
);
set local role authenticated;

-- 8.3 Bob lit le nom de Dina comme la liste des membres du cercle, et son propre profil.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select p.full_name
   from public.circle_members cm
   join public.profiles p on p.id = cm.profile_id
   where cm.care_recipient_id = '40000000-0000-0000-0000-000000000001'
     and cm.profile_id = '10000000-0000-0000-0000-0000000000f6'),
  'Dina Martin',
  'Bob lit le nom de Dina depuis la liste des membres du cercle'
);

select is(
  (select display_name || ' / ' || email from public.profiles where id = '10000000-0000-0000-0000-0000000000b2'),
  'Bob / bob-famille@example.test',
  'Bob lit son propre profil'
);

select is(
  public.my_phone(),
  '0600000002',
  'Bob lit son propre téléphone par my_phone'
);

select lives_ok(
  $$update public.profiles set phone = '0600000003' where id = '10000000-0000-0000-0000-0000000000b2'$$,
  'Bob peut changer son téléphone'
);

select throws_ok(
  $$insert into public.organization_staff (profile_id, organization_id)
    values ('10000000-0000-0000-0000-0000000000b2', '20000000-0000-0000-0000-000000000002')$$,
  '42501', null,
  'Bob ne se rattache à aucune structure en écrivant organization_staff'
);

-- 8.4 Dina ne remplit plus elle-même son joined_at : l'ancien chemin
--     d'acceptation est fermé (#158). Elle rejoint un cercle par un lien
--     (accept_circle_invitation, testé dans accept_circle_invitation.test.sql).
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000f6","role":"authenticated"}';

select throws_ok(
  $$update public.circle_members set joined_at = now()
    where care_recipient_id = '40000000-0000-0000-0000-000000000004'
      and profile_id = '10000000-0000-0000-0000-0000000000f6'$$,
  '42501', null,
  'Dina n''accepte plus une ligne en attente en remplissant son joined_at'
);

-- 8.5 Ajout manuel d'une tâche (tasks_insert) : un membre du cercle le peut,
--     un membre d'un autre cercle non.
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('40000000-0000-0000-0000-000000000001', 'Acheter du pain', 'course', '10000000-0000-0000-0000-0000000000f6')$$,
  'Dina, membre du cercle de Simone, peut ajouter une tâche à son planning'
);

set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('40000000-0000-0000-0000-000000000001', 'Fausse tâche', 'course', '10000000-0000-0000-0000-0000000000c3')$$,
  '42501', null,
  'Carol, membre d''un autre cercle, ne peut pas ajouter de tâche au planning de Simone'
);

-- 9. Attaques du tour 3 de revue.

-- 9.1 Carol lie l'inscription de Leurre à une tâche du cercle de Simone.
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, task_id)
    values (
      '30000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000004',
      '10000000-0000-0000-0000-0000000000c3',
      '60000000-0000-0000-0000-000000000001'
    )$$,
  '42501', null,
  'Carol ne lie pas une inscription à la tâche d''un autre cercle'
);

-- 9.2 Bob refuse l'activité d'Alice pour Simone : Alice ne lit plus ni sa fiche,
--     ni son nom par la fonction (#84), qui le rendait tant que l'inscription tenait.
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
update public.registrations set status = 'refusee'
  where id = '50000000-0000-0000-0000-000000000001';

set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select count(*)::int from public.care_recipients where id = '40000000-0000-0000-0000-000000000001')
  + (select count(*)::int from public.registered_care_recipient_names()
     where care_recipient_id = '40000000-0000-0000-0000-000000000001'),
  0,
  'Alice ne lit plus ni la fiche ni le nom de Simone une fois l''inscription refusée'
);

-- 9.3 La politique restrictive tient seule : si une migration remplace
--     registrations_insert par une règle sans lien, Dave reste refusé.
reset role;
drop policy "registrations_insert" on public.registrations;
create policy "registrations_insert" on public.registrations for insert to authenticated with check (true);
set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by)
    values (
      '30000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-0000000000d4'
    )$$,
  '42501', null,
  'registrations_insert_linked_care_recipient refuse seule l''inscription d''une personne aidée non liée'
);

select * from finish();
rollback;
