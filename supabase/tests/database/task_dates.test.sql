-- Tests pgTAP de la fin et de la réalisation d'une tâche (migration
-- 20261206200000_task_dates.sql) : tasks.ends_at se saisit, tasks.done_at
-- ne se pose que par la base, quand la tâche passe en fait.
-- Lancer : npx supabase test db
begin;
select plan(10);

-- Paul a créé Rose et en est le principal, Mia est membre (a accepté).
insert into auth.users (id, email, raw_user_meta_data) values
  ('11900000-0000-0000-0000-0000000000a1', 'paul-dates@example.test', '{"display_name":"Paul"}'),
  ('11900000-0000-0000-0000-0000000000b2', 'mia-dates@example.test', '{"display_name":"Mia"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('41900000-0000-0000-0000-000000000001', 'Rose', '11900000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('41900000-0000-0000-0000-000000000001', '11900000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('41900000-0000-0000-0000-000000000001', '11900000-0000-0000-0000-0000000000b2', 'membre', now());

insert into public.tasks (id, care_recipient_id, title, type, due_at, created_by) values
  ('51900000-0000-0000-0000-000000000001', '41900000-0000-0000-0000-000000000001', 'Coiffeur', 'accompagnement',
   '2026-12-12 09:30+01', '11900000-0000-0000-0000-0000000000a1'),
  ('51900000-0000-0000-0000-000000000002', '41900000-0000-0000-0000-000000000001', 'Courses', 'course',
   '2026-12-08 10:00+01', '11900000-0000-0000-0000-0000000000a1');

set local role authenticated;
set local request.jwt.claims = '{"sub":"11900000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 1. Un membre saisit la fin : la durée se lit de due_at à ends_at.
select lives_ok(
  $$update public.tasks set ends_at = '2026-12-12 10:30+01'
     where id = '51900000-0000-0000-0000-000000000001'$$,
  'un membre du cercle saisit la fin d''une tâche'
);

-- 2. Une fin avant le début est refusée.
select throws_ok(
  $$update public.tasks set ends_at = '2026-12-12 08:00+01'
     where id = '51900000-0000-0000-0000-000000000001'$$,
  '23514', 'new row for relation "tasks" violates check constraint "tasks_ends_after_due"',
  'une fin avant l''échéance est refusée'
);

-- 3. done_at ne s'écrit pas à la main.
select throws_ok(
  $$update public.tasks set done_at = now() where id = '51900000-0000-0000-0000-000000000002'$$,
  '42501', 'permission denied for table tasks',
  'done_at ne se modifie pas par l''API'
);

-- 4. Passer en fait pose done_at.
update public.tasks set status = 'fait' where id = '51900000-0000-0000-0000-000000000002';
select isnt(
  (select done_at from public.tasks where id = '51900000-0000-0000-0000-000000000002'),
  null,
  'passer une tâche en fait pose sa date de réalisation'
);

-- 5. Rester en fait garde la date d'origine, même si on retouche la note.
-- now() est figé dans la transaction du test : on pose d'abord une date
-- passée, trigger coupé, pour voir qu'elle n'est pas remplacée.
reset role;
alter table public.tasks disable trigger tasks_set_done_at;
update public.tasks set done_at = '2026-12-08 11:00+01' where id = '51900000-0000-0000-0000-000000000002';
alter table public.tasks enable trigger tasks_set_done_at;
set local role authenticated;
update public.tasks set note = 'Pain oublié' where id = '51900000-0000-0000-0000-000000000002';
select is(
  (select done_at from public.tasks where id = '51900000-0000-0000-0000-000000000002'),
  '2026-12-08 11:00+01'::timestamptz,
  'une tâche déjà faite garde sa date de réalisation'
);

-- 6. Revenir en arrière efface done_at.
update public.tasks set status = 'pris_en_charge' where id = '51900000-0000-0000-0000-000000000002';
select is(
  (select done_at from public.tasks where id = '51900000-0000-0000-0000-000000000002'),
  null,
  'une tâche qui n''est plus faite perd sa date de réalisation'
);

-- 7. Une tâche qui naît faite reçoit done_at, quoi que dise l'insertion.
insert into public.tasks (id, care_recipient_id, title, type, status, created_by, done_at) values
  ('51900000-0000-0000-0000-000000000003', '41900000-0000-0000-0000-000000000001', 'Taxi', 'depense', 'fait',
   '11900000-0000-0000-0000-0000000000b2', '2000-01-01');
select ok(
  (select done_at > '2026-01-01' from public.tasks where id = '51900000-0000-0000-0000-000000000003'),
  'une tâche qui naît faite reçoit la date du jour, pas celle envoyée'
);

-- 8. Une tâche qui naît à faire n'a pas de done_at, même envoyé.
insert into public.tasks (id, care_recipient_id, title, type, created_by, done_at) values
  ('51900000-0000-0000-0000-000000000004', '41900000-0000-0000-0000-000000000001', 'Pharmacie', 'course',
   '11900000-0000-0000-0000-0000000000b2', '2000-01-01');
select is(
  (select done_at from public.tasks where id = '51900000-0000-0000-0000-000000000004'),
  null,
  'une tâche qui naît à faire n''a pas de date de réalisation'
);

-- 9. Un compte hors du cercle ne saisit pas la fin (RLS tasks_update).
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000dead","role":"authenticated"}';
update public.tasks set ends_at = '2026-12-12 12:00+01' where id = '51900000-0000-0000-0000-000000000001';
reset role;
select is(
  (select ends_at from public.tasks where id = '51900000-0000-0000-0000-000000000001'),
  '2026-12-12 10:30+01'::timestamptz,
  'un compte hors du cercle ne change pas la fin'
);

-- 10. Une tâche peut être faite avant son échéance.
insert into public.tasks (id, care_recipient_id, title, type, status, due_at, created_by) values
  ('51900000-0000-0000-0000-000000000005', '41900000-0000-0000-0000-000000000001', 'Courses en avance', 'course', 'fait',
   now() + interval '1 month', '11900000-0000-0000-0000-0000000000a1');

select is(
  (select done_at from public.tasks where id = '51900000-0000-0000-0000-000000000005'),
  now(),
  'une tâche faite en avance reçoit la date de réalisation courante'
);

select * from finish();
rollback;
