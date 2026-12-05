-- Tests pgTAP du payeur réservé aux dépenses (migration
-- 20261205240000_task_paid_by_expense_only.sql, #118) : tasks.paid_by ne se
-- remplit que sur une tâche de type depense.
-- Lancer : npx supabase test db
begin;
select plan(9);

-- Données posées en superutilisateur : Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté). Tous deux sont des payeurs valables pour le
-- trigger tasks_guard_paid_by : seul le type de la tâche fait la différence.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11800000-0000-0000-0000-0000000000a1', 'paul-depense@example.test', '{"display_name":"Paul"}'),
  ('11800000-0000-0000-0000-0000000000b2', 'mia-depense@example.test', '{"display_name":"Mia"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('41800000-0000-0000-0000-000000000001', 'Rose', '11800000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('41800000-0000-0000-0000-000000000001', '11800000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('41800000-0000-0000-0000-000000000001', '11800000-0000-0000-0000-0000000000b2', 'membre', now());

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('51800000-0000-0000-0000-000000000001', '41800000-0000-0000-0000-000000000001', 'Pharmacie', 'depense',
   '11800000-0000-0000-0000-0000000000a1'),
  ('51800000-0000-0000-0000-000000000002', '41800000-0000-0000-0000-000000000001', 'Courses', 'course',
   '11800000-0000-0000-0000-0000000000a1'),
  ('51800000-0000-0000-0000-000000000003', '41800000-0000-0000-0000-000000000001', 'Taxi', 'depense',
   '11800000-0000-0000-0000-0000000000a1');

-- 1. La contrainte est validée : elle couvre aussi les lignes d'avant la migration.
select ok(
  (select convalidated from pg_constraint
    where conrelid = 'public.tasks'::regclass
      and conname = 'tasks_paid_by_expense_only'),
  'la contrainte tasks_paid_by_expense_only existe et est validée'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"11800000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 2. Mia pose le payeur d'une dépense.
select lives_ok(
  $$update public.tasks set paid_by = '11800000-0000-0000-0000-0000000000b2'
     where id = '51800000-0000-0000-0000-000000000001'$$,
  'une dépense accepte un payeur'
);

-- 3. Une course n'a pas de payeur, même du cercle.
select throws_ok(
  $$update public.tasks set paid_by = '11800000-0000-0000-0000-0000000000b2'
     where id = '51800000-0000-0000-0000-000000000002'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_paid_by_expense_only"',
  'une tâche qui n''est pas une dépense refuse un payeur'
);

-- 4. Une tâche ne naît pas avec un payeur si elle n'est pas une dépense.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41800000-0000-0000-0000-000000000001', 'Rendez-vous', 'rdv',
            '11800000-0000-0000-0000-0000000000b2', '11800000-0000-0000-0000-0000000000b2')$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_paid_by_expense_only"',
  'une tâche ne naît pas avec un payeur hors dépense'
);

select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41800000-0000-0000-0000-000000000001', 'Pain', 'depense',
            '11800000-0000-0000-0000-0000000000b2', '11800000-0000-0000-0000-0000000000b2')$$,
  'une dépense peut naître avec un payeur'
);

-- 5. Une dépense payée ne change pas de type : la base refuse plutôt que
-- d'effacer le payeur en silence.
select throws_ok(
  $$update public.tasks set type = 'course'
     where id = '51800000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_paid_by_expense_only"',
  'une dépense payée ne passe pas à un autre type'
);

select is(
  (select paid_by from public.tasks where id = '51800000-0000-0000-0000-000000000001'),
  '11800000-0000-0000-0000-0000000000b2'::uuid,
  'le payeur de la dépense est resté en place'
);

-- 6. Retirer le payeur et changer le type dans le même geste reste possible.
select lives_ok(
  $$update public.tasks set type = 'course', paid_by = null
     where id = '51800000-0000-0000-0000-000000000001'$$,
  'retirer le payeur permet de changer le type'
);

-- 7. Une dépense sans payeur change de type librement.
select lives_ok(
  $$update public.tasks set type = 'accompagnement'
     where id = '51800000-0000-0000-0000-000000000003'$$,
  'une dépense sans payeur change de type'
);

select * from finish();
rollback;
