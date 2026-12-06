-- Tests pgTAP du montant positif sur les dépenses (migration
-- 20261207100000_tasks_positive_amount.sql) : tasks.amount doit être null ou
-- strictement positif et réservé aux tâches de type depense.
-- Lancer : npx supabase test db
begin;
select plan(11);

-- Paul a créé Rose et en est le principal, Mia est membre (a accepté).
insert into auth.users (id, email, raw_user_meta_data) values
  ('12000000-0000-0000-0000-0000000000a1', 'paul-amount@example.test', '{"display_name":"Paul"}'),
  ('12000000-0000-0000-0000-0000000000b2', 'mia-amount@example.test', '{"display_name":"Mia"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('42000000-0000-0000-0000-000000000001', 'Rose', '12000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('42000000-0000-0000-0000-000000000001', '12000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('42000000-0000-0000-0000-000000000001', '12000000-0000-0000-0000-0000000000b2', 'membre', now());

insert into public.tasks (id, care_recipient_id, title, type, amount, created_by) values
  ('52000000-0000-0000-0000-000000000001', '42000000-0000-0000-0000-000000000001', 'Pharmacie', 'depense',
   15.00, '12000000-0000-0000-0000-0000000000a1'),
  ('52000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000001', 'Courses', 'course',
   null, '12000000-0000-0000-0000-0000000000a1');

-- 1. La contrainte est validée : elle couvre aussi les lignes d'avant la migration.
select ok(
  (select convalidated from pg_constraint
    where conrelid = 'public.tasks'::regclass
      and conname = 'tasks_positive_amount'),
  'la contrainte tasks_positive_amount existe et est validée'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"12000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 2. Une dépense avec montant négatif est refusée à l'insertion.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Erreur', 'depense', -500,
            '12000000-0000-0000-0000-0000000000b2')$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'une dépense refuse un montant négatif à la création'
);

-- 3. Une dépense avec montant nul est refusée à l'insertion.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Gratuit', 'depense', 0,
            '12000000-0000-0000-0000-0000000000b2')$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'une dépense refuse un montant nul à la création'
);

-- 4. Une course avec un montant est refusée à l'insertion.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Pain', 'course', 10,
            '12000000-0000-0000-0000-0000000000b2')$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'une course refuse un montant à la création'
);

-- 5. Un rendez-vous avec un montant est refusé à l'insertion.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Médecin', 'rdv', 10,
            '12000000-0000-0000-0000-0000000000b2')$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'un rendez-vous refuse un montant à la création'
);

-- 6. Une dépense avec un montant positif est acceptée.
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Taxi', 'depense', 12.50,
            '12000000-0000-0000-0000-0000000000b2')$$,
  'une dépense accepte un montant positif'
);

-- 7. Une dépense sans montant (null) est acceptée.
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, amount, created_by)
    values ('42000000-0000-0000-0000-000000000001', 'Boulangerie', 'depense', null,
            '12000000-0000-0000-0000-0000000000b2')$$,
  'une dépense accepte un montant null'
);

-- 8. Passer le montant d'une dépense à une valeur négative est refusé.
select throws_ok(
  $$update public.tasks set amount = -10
     where id = '52000000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'la mise à jour vers un montant négatif est refusée'
);

-- 9. Passer le montant d'une dépense à zéro est refusé.
select throws_ok(
  $$update public.tasks set amount = 0
     where id = '52000000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'la mise à jour vers un montant nul est refusée'
);

-- 10. Poser un montant sur une course est refusé.
select throws_ok(
  $$update public.tasks set amount = 10
     where id = '52000000-0000-0000-0000-000000000002'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_positive_amount"',
  'la mise à jour d''une course avec un montant est refusée'
);

-- 11. Effacer le montant d'une dépense (null) est accepté.
select lives_ok(
  $$update public.tasks set amount = null
     where id = '52000000-0000-0000-0000-000000000001'$$,
  'effacer le montant d''une dépense vers null est accepté'
);

select * from finish();
rollback;
