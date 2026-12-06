-- Tests pgTAP des bornes de longueur sur tasks.note, activities.description,
-- organizations.name et organizations.address (20261207100900_text_length_bounds.sql).
-- Lancer : npx supabase test db
begin;
select plan(13);

-- 1. Présence et validation des quatre contraintes.
select ok(
  exists (
    select 1 from pg_constraint
     where conrelid = 'public.tasks'::regclass
       and conname = 'tasks_note_length_check'
       and contype = 'c'
       and convalidated
  ),
  'la contrainte tasks_note_length_check existe et est validée'
);

select ok(
  exists (
    select 1 from pg_constraint
     where conrelid = 'public.activities'::regclass
       and conname = 'activities_description_length_check'
       and contype = 'c'
       and convalidated
  ),
  'la contrainte activities_description_length_check existe et est validée'
);

select ok(
  exists (
    select 1 from pg_constraint
     where conrelid = 'public.organizations'::regclass
       and conname = 'organizations_name_length_check'
       and contype = 'c'
       and convalidated
  ),
  'la contrainte organizations_name_length_check existe et est validée'
);

select ok(
  exists (
    select 1 from pg_constraint
     where conrelid = 'public.organizations'::regclass
       and conname = 'organizations_address_length_check'
       and contype = 'c'
       and convalidated
  ),
  'la contrainte organizations_address_length_check existe et est validée'
);

-- Données de base pour les tests d'insertion et de mise à jour.
insert into auth.users (id, email, raw_user_meta_data) values
  ('27000000-0000-0000-0000-0000000000a1', 'paul-27@example.test', '{"display_name":"Paul"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('27000000-0000-0000-0000-0000000000b1', 'Rose', '27000000-0000-0000-0000-0000000000a1');

insert into public.organizations (id, name, type, address) values
  ('27000000-0000-0000-0000-0000000000c1', 'Club des Lilas', 'association', '10 rue des Lilas');

-- 2. Valeurs valides à la borne ou dans les bornes.
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, note, created_by)
    values ('27000000-0000-0000-0000-0000000000b1', 'Course', 'course', repeat('a', 2000), '27000000-0000-0000-0000-0000000000a1')$$,
  'une note de tâche de 2000 caractères est acceptée'
);

select lives_ok(
  $$insert into public.activities (organization_id, title, description, starts_at, ends_at, location, capacity, theme)
    values ('27000000-0000-0000-0000-0000000000c1', 'Atelier', repeat('b', 5000), now(), now() + interval '1 hour', 'Salle A', 10, 'Loisirs')$$,
  'une description d''activité de 5000 caractères est acceptée'
);

select lives_ok(
  $$insert into public.organizations (name, type, address)
    values ('AB', 'association', '12 avenue Jean Jaurès')$$,
  'un nom de structure de 2 caractères et une adresse valide sont acceptés'
);

-- 3. Dépassements refusés avec le code 23514.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, note, created_by)
    values ('27000000-0000-0000-0000-0000000000b1', 'Course', 'course', repeat('a', 2001), '27000000-0000-0000-0000-0000000000a1')$$,
  '23514',
  'new row for relation "tasks" violates check constraint "tasks_note_length_check"',
  'une note de tâche de 2001 caractères est refusée'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, description, starts_at, ends_at, location, capacity, theme)
    values ('27000000-0000-0000-0000-0000000000c1', 'Atelier', repeat('b', 5001), now(), now() + interval '1 hour', 'Salle A', 10, 'Loisirs')$$,
  '23514',
  'new row for relation "activities" violates check constraint "activities_description_length_check"',
  'une description d''activité de 5001 caractères est refusée'
);

select throws_ok(
  $$insert into public.organizations (name, type, address)
    values ('A', 'association', '12 avenue Jean Jaurès')$$,
  '23514',
  null,
  'un nom de structure de 1 caractère est refusé'
);

select throws_ok(
  $$insert into public.organizations (name, type, address)
    values (repeat('c', 201), 'association', '12 avenue Jean Jaurès')$$,
  '23514',
  null,
  'un nom de structure de 201 caractères est refusé'
);

select throws_ok(
  $$insert into public.organizations (name, type, address)
    values ('Club Valide', 'association', repeat('d', 501))$$,
  '23514',
  null,
  'une adresse de structure de 501 caractères est refusée'
);

-- 4. Comptage en caractères (multioctets) et non en octets.
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, note, created_by)
    values ('27000000-0000-0000-0000-0000000000b1', 'Course', 'course', repeat('é', 2000), '27000000-0000-0000-0000-0000000000a1')$$,
  'une note de 2000 caractères accentués est acceptée'
);

select * from finish();
rollback;
