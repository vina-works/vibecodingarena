-- Tests pgTAP du trigger tasks_guard_paid_by (migration
-- 20261206020000_task_paid_by_no_circle_leak.sql, #117) : un profil hors du
-- cercle reçoit la même erreur quel que soit le payeur proposé. Sinon l'erreur
-- lui apprendrait si un profil est membre d'un cercle qui n'est pas le sien.
-- Lancer : npx supabase test db
begin;
select plan(4);

-- Données posées en superutilisateur : Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté). Zoé est principale d'un autre cercle (Jean) et
-- connaît les identifiants de Rose et de Mia, comme un membre retiré du cercle.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11700000-0000-0000-0000-0000000000a1', 'paul-fuite@example.test', '{"display_name":"Paul"}'),
  ('11700000-0000-0000-0000-0000000000b2', 'mia-fuite@example.test', '{"display_name":"Mia"}'),
  ('11700000-0000-0000-0000-0000000000d4', 'zoe-fuite@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('41700000-0000-0000-0000-000000000001', 'Rose', '11700000-0000-0000-0000-0000000000a1'),
  ('41700000-0000-0000-0000-000000000002', 'Jean', '11700000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('41700000-0000-0000-0000-000000000001', '11700000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('41700000-0000-0000-0000-000000000001', '11700000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('41700000-0000-0000-0000-000000000002', '11700000-0000-0000-0000-0000000000d4', 'principal', now());

set local role authenticated;

-- Zoé, hors du cercle de Rose.
set local request.jwt.claims = '{"sub":"11700000-0000-0000-0000-0000000000d4","role":"authenticated"}';

-- 1. Avec un payeur membre du cercle de Rose : la RLS refuse. C'était déjà le
--    cas avant #117 : ce test sert de référence au test 2, qui est la preuve
--    (il donnait 23514 avant la migration).
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41700000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '11700000-0000-0000-0000-0000000000d4', '11700000-0000-0000-0000-0000000000b2')$$,
  '42501', 'new row violates row-level security policy for table "tasks"',
  'hors du cercle, un payeur membre donne 42501'
);

-- 2. Avec un payeur hors du cercle de Rose (elle-même) : la même erreur.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41700000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '11700000-0000-0000-0000-0000000000d4', '11700000-0000-0000-0000-0000000000d4')$$,
  '42501', 'new row violates row-level security policy for table "tasks"',
  'hors du cercle, un payeur hors du cercle donne aussi 42501'
);

-- Mia, membre du cercle de Rose : la vérification du payeur ne change pas.
set local request.jwt.claims = '{"sub":"11700000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 3. Un membre qui propose un payeur hors du cercle reçoit toujours 23514.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41700000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '11700000-0000-0000-0000-0000000000b2', '11700000-0000-0000-0000-0000000000d4')$$,
  '23514', 'payer must be a member of the circle',
  'dans le cercle, un payeur hors du cercle donne toujours 23514'
);

-- 4. Sans compte (seed, Edge Function), le payeur est toujours vérifié.
reset role;
set local request.jwt.claims = '';

select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('41700000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '11700000-0000-0000-0000-0000000000a1', '11700000-0000-0000-0000-0000000000d4')$$,
  '23514', 'payer must be a member of the circle',
  'sans compte, un payeur hors du cercle donne toujours 23514'
);

select * from finish();
rollback;
