-- Tests pgTAP de la migration 20261205190000_organization_reads_registered_names_only.sql
-- (#84) : une structure ne lit que le nom des personnes aidées inscrites à ses
-- activités, par registered_care_recipient_names ; le cercle et l'EHPAD d'accueil
-- lisent toujours la fiche complète.
-- Lancer : npx supabase test db
-- Chaque test ne compte que ses propres lignes.
begin;
select plan(18);

-- Données posées en superutilisateur, pour ne dépendre d'aucun droit testé.
-- Alice (Club des Lilas), Dave (Club des Saules), Erin (EHPAD des Ormes),
-- Bob (famille de Simone, Lucien, Rose et Nina, sans structure).
insert into auth.users (id, email, raw_user_meta_data) values
  ('13000000-0000-0000-0000-0000000000a1', 'alice-noms@example.test', '{"display_name":"Alice"}'),
  ('13000000-0000-0000-0000-0000000000b2', 'bob-noms@example.test', '{"display_name":"Bob"}'),
  ('13000000-0000-0000-0000-0000000000d4', 'dave-noms@example.test', '{"display_name":"Dave"}'),
  ('13000000-0000-0000-0000-0000000000e5', 'erin-noms@example.test', '{"display_name":"Erin"}');

insert into public.organizations (id, name, type, address) values
  ('23000000-0000-0000-0000-000000000001', 'Club des Lilas', 'association', '12 rue Nationale, Lille'),
  ('23000000-0000-0000-0000-000000000002', 'Club des Saules', 'association', '2 rue des Saules, Lens'),
  ('23000000-0000-0000-0000-000000000003', 'EHPAD des Ormes', 'ehpad', '3 rue des Ormes, Lens');

update public.profiles set organization_id = '23000000-0000-0000-0000-000000000001'
  where id = '13000000-0000-0000-0000-0000000000a1';
update public.profiles set organization_id = '23000000-0000-0000-0000-000000000002'
  where id = '13000000-0000-0000-0000-0000000000d4';
update public.profiles set organization_id = '23000000-0000-0000-0000-000000000003'
  where id = '13000000-0000-0000-0000-0000000000e5';

-- Deux activités d'Alice, une de Dave.
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('33000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', 'Atelier chant',
   '2027-03-10 14:00:00+01', '2027-03-10 16:00:00+01', 'Salle polyvalente', 15, 'Chant'),
  ('33000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', 'Belote',
   '2027-03-12 15:00:00+01', '2027-03-12 17:00:00+01', 'Foyer', 20, 'Jeux'),
  ('33000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000002', 'Loto',
   '2027-03-14 15:00:00+01', '2027-03-14 17:00:00+01', 'Salle des fêtes', 30, 'Jeux');

-- Simone est résidente de l'EHPAD d'Erin. Toutes ont une date de naissance et des
-- centres d'intérêt : une fiche vide ne prouverait pas que la structure ne les lit pas.
insert into public.care_recipients (id, full_name, birth_date, interests, ehpad_id, created_by) values
  ('43000000-0000-0000-0000-000000000001', 'Simone', '1938-04-02', array['chant', 'jardin'],
   '23000000-0000-0000-0000-000000000003', '13000000-0000-0000-0000-0000000000b2'),
  ('43000000-0000-0000-0000-000000000002', 'Lucien', '1941-09-15', array['belote'],
   null, '13000000-0000-0000-0000-0000000000b2'),
  ('43000000-0000-0000-0000-000000000003', 'Rose', '1936-01-20', array['lecture'],
   null, '13000000-0000-0000-0000-0000000000b2'),
  ('43000000-0000-0000-0000-000000000004', 'Nina', '1944-06-30', array['cuisine'],
   null, '13000000-0000-0000-0000-0000000000b2'),
  ('43000000-0000-0000-0000-000000000005', 'Gaston', '1939-11-11', array['loto'],
   null, '13000000-0000-0000-0000-0000000000b2');

-- Simone : proposee à l'atelier chant et à la belote d'Alice.
-- Lucien : acceptee à la belote. Rose : refusee à l'atelier chant.
-- Gaston : proposee au loto de Dave. Nina : inscrite nulle part.
insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
  ('33000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000b2', 'proposee'),
  ('33000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-0000000000b2', 'proposee'),
  ('33000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000002', '13000000-0000-0000-0000-0000000000b2', 'acceptee'),
  ('33000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000003', '13000000-0000-0000-0000-0000000000b2', 'refusee'),
  ('33000000-0000-0000-0000-000000000003', '43000000-0000-0000-0000-000000000005', '13000000-0000-0000-0000-0000000000b2', 'proposee');

-- 1. Visiteur anonyme : pas d'accès à la fonction.
set local role anon;

select throws_ok(
  $$select * from public.registered_care_recipient_names()$$,
  '42501', null,
  'anon n''appelle pas registered_care_recipient_names'
);

-- 2. Alice ne lit plus la fiche des personnes inscrites à ses activités.
set local role authenticated;
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients where id = '43000000-0000-0000-0000-000000000002'),
  0,
  'Alice ne lit pas la fiche de Lucien, inscription acceptee à son activité'
);

select is(
  (select count(*)::int from public.care_recipients where id = '43000000-0000-0000-0000-000000000001'),
  0,
  'Alice ne lit pas la fiche de Simone, inscription proposee à son activité'
);

select is(
  (select count(*)::int from public.care_recipients
   where id in ('43000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000002',
                '43000000-0000-0000-0000-000000000003', '43000000-0000-0000-0000-000000000004',
                '43000000-0000-0000-0000-000000000005')),
  0,
  'Alice ne lit aucune fiche, donc ni date de naissance ni centres d''intérêt'
);

-- 3. Elle obtient le nom par la fonction, pour une inscription proposee ou acceptee.
select is(
  (select string_agg(full_name, ', ' order by full_name)
   from public.registered_care_recipient_names('33000000-0000-0000-0000-000000000001')),
  'Simone',
  'Alice obtient le nom de Simone (proposee) pour l''atelier chant, pas celui de Rose (refusee)'
);

select is(
  (select string_agg(full_name, ', ' order by full_name)
   from public.registered_care_recipient_names('33000000-0000-0000-0000-000000000002')),
  'Lucien, Simone',
  'Alice obtient le nom de Lucien (acceptee) et de Simone (proposee) pour la belote'
);

select is(
  (select care_recipient_id
   from public.registered_care_recipient_names('33000000-0000-0000-0000-000000000002')
   where full_name = 'Lucien'),
  '43000000-0000-0000-0000-000000000002'::uuid,
  'la fonction rend l''id de la personne aidée avec son nom'
);

select is(
  (select string_agg(full_name, ', ' order by full_name)
   from public.registered_care_recipient_names()),
  'Lucien, Simone',
  'sans activité précisée, Alice obtient chaque inscrit une seule fois, sur ses seules activités'
);

-- 4. Rien pour une inscription refusee, une personne non inscrite, l'activité d'une autre structure.
select is(
  (select count(*)::int from public.registered_care_recipient_names()
   where care_recipient_id = '43000000-0000-0000-0000-000000000003'),
  0,
  'Alice n''obtient pas le nom de Rose, inscription refusee'
);

select is(
  (select count(*)::int from public.registered_care_recipient_names()
   where care_recipient_id = '43000000-0000-0000-0000-000000000004'),
  0,
  'Alice n''obtient pas le nom de Nina, inscrite nulle part'
);

select is(
  (select count(*)::int from public.registered_care_recipient_names('33000000-0000-0000-0000-000000000003')),
  0,
  'Alice n''obtient aucun nom pour le loto de Dave'
);

-- 5. La fonction ne rend que l'id et le nom.
select throws_ok(
  $$select birth_date from public.registered_care_recipient_names()$$,
  '42703', null,
  'la fonction ne rend pas la date de naissance'
);

-- 6. Dave n'obtient que les inscrits de son activité.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select string_agg(full_name, ', ' order by full_name)
   from public.registered_care_recipient_names()),
  'Gaston',
  'Dave n''obtient que Gaston, inscrit à son loto'
);

-- 7. Bob, sans structure, n'obtient rien par la fonction.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select count(*)::int from public.registered_care_recipient_names()),
  0,
  'un compte sans structure n''obtient aucun nom'
);

-- 8. La famille lit toujours la fiche complète.
select is(
  (select birth_date::text || ' / ' || array_to_string(interests, ', ')
   from public.care_recipients where id = '43000000-0000-0000-0000-000000000001'),
  '1938-04-02 / chant, jardin',
  'Bob lit la date de naissance et les centres d''intérêt de Simone'
);

select is(
  (select birth_date::text || ' / ' || array_to_string(interests, ', ')
   from public.care_recipients where id = '43000000-0000-0000-0000-000000000002'),
  '1941-09-15 / belote',
  'Bob lit la fiche complète de Lucien, inscrit à une activité'
);

-- 9. L'EHPAD d'accueil lit toujours la fiche complète de sa résidente.
set local request.jwt.claims = '{"sub":"13000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select birth_date::text || ' / ' || array_to_string(interests, ', ')
   from public.care_recipients where id = '43000000-0000-0000-0000-000000000001'),
  '1938-04-02 / chant, jardin',
  'Erin lit la fiche complète de Simone, résidente de son EHPAD'
);

select is(
  (select count(*)::int from public.care_recipients where id = '43000000-0000-0000-0000-000000000002'),
  0,
  'Erin ne lit pas la fiche de Lucien, qui n''est pas son résident'
);

select * from finish();
rollback;
