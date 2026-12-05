-- Tests de sécurité pgTAP pour les tables métier (organizations, care_recipients,
-- circle_members, tasks, activities, registrations, journal_entries).
-- Lancer : npx supabase test db
begin;
select plan(18);

-- Trois utilisateurs : Alice (association), Bob (famille de Simone), Carol (tiers).
insert into auth.users (id, email, raw_user_meta_data) values
  ('10000000-0000-0000-0000-0000000000a1', 'alice-asso@example.test', '{"display_name":"Alice"}'),
  ('10000000-0000-0000-0000-0000000000b2', 'bob-famille@example.test', '{"display_name":"Bob"}'),
  ('10000000-0000-0000-0000-0000000000c3', 'carol-tiers@example.test', '{"display_name":"Carol"}');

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

-- 2. Alice crée son association et s'y rattache.
set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

insert into public.organizations (id, name, type, address) values
  ('20000000-0000-0000-0000-000000000001', 'Club des Lilas', 'association', '12 rue Nationale, Lille');

update public.profiles
  set organization_id = '20000000-0000-0000-0000-000000000001'
  where id = '10000000-0000-0000-0000-0000000000a1';

select lives_ok(
  $$insert into public.activities (id, organization_id, title, description, starts_at, ends_at, location, capacity, theme)
    values (
      '30000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001',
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
  $$update public.profiles
    set organization_id = '20000000-0000-0000-0000-000000000001'
    where id = '10000000-0000-0000-0000-0000000000b2'$$,
  '42501', null,
  'Bob ne peut pas rattacher son profil à une structure déjà occupée'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme)
    values (
      '20000000-0000-0000-0000-000000000001',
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

select is(
  (select full_name from public.care_recipients where id = '40000000-0000-0000-0000-000000000001'),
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

select * from finish();
rollback;
