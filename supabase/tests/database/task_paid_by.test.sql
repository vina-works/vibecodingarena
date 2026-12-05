-- Tests pgTAP du payeur d'une dépense (migration 20261205230000_task_paid_by.sql,
-- #27) : tasks.paid_by ne désigne qu'un membre du cercle de la personne aidée.
-- Lancer : npx supabase test db
begin;
select plan(15);

-- Données posées en superutilisateur : Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté), Ivan est invité (n'a pas encore accepté), Zoé
-- n'est dans aucun cercle, Léa est principale d'un autre cercle (Jean).
insert into auth.users (id, email, raw_user_meta_data) values
  ('27000000-0000-0000-0000-0000000000a1', 'paul-payeur@example.test', '{"display_name":"Paul"}'),
  ('27000000-0000-0000-0000-0000000000b2', 'mia-payeur@example.test', '{"display_name":"Mia"}'),
  ('27000000-0000-0000-0000-0000000000c3', 'ivan-payeur@example.test', '{"display_name":"Ivan"}'),
  ('27000000-0000-0000-0000-0000000000d4', 'zoe-payeur@example.test', '{"display_name":"Zoé"}'),
  ('27000000-0000-0000-0000-0000000000e5', 'lea-payeur@example.test', '{"display_name":"Léa"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('47000000-0000-0000-0000-000000000001', 'Rose', '27000000-0000-0000-0000-0000000000a1'),
  ('47000000-0000-0000-0000-000000000002', 'Jean', '27000000-0000-0000-0000-0000000000e5');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('47000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('47000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('47000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('47000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-0000000000e5', 'principal', now());

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('57000000-0000-0000-0000-000000000001', '47000000-0000-0000-0000-000000000001', 'Pharmacie', 'depense',
   '27000000-0000-0000-0000-0000000000a1');

-- 1. Un membre du cercle a le droit de poser le payeur.
select ok(
  has_column_privilege('authenticated', 'public.tasks', 'paid_by', 'UPDATE'),
  'authenticated peut modifier tasks.paid_by'
);

set local role authenticated;

-- Mia, membre qui a accepté.
set local request.jwt.claims = '{"sub":"27000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 2. Mia se désigne payeuse.
select lives_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000b2'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  'un membre qui a accepté peut être le payeur'
);

select is(
  (select paid_by from public.tasks where id = '57000000-0000-0000-0000-000000000001'),
  '27000000-0000-0000-0000-0000000000b2'::uuid,
  'le payeur enregistré est Mia'
);

-- 3. Mia désigne Paul, le principal.
select lives_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000a1'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  'le principal peut être le payeur'
);

-- 4. Zoé n'est dans aucun cercle.
select throws_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000d4'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', 'payer must be a member of the circle',
  'un profil hors de tout cercle n''est pas payeur'
);

-- 5. Léa est d'un autre cercle.
select throws_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000e5'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', 'payer must be a member of the circle',
  'un membre d''un autre cercle n''est pas payeur'
);

-- 6. Ivan n'a pas accepté son invitation.
select throws_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000c3'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', 'payer must be a member of the circle',
  'un invité qui n''a pas accepté n''est pas payeur'
);

-- 7. L'insert est vérifié aussi.
select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('47000000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '27000000-0000-0000-0000-0000000000b2', '27000000-0000-0000-0000-0000000000d4')$$,
  '23514', 'payer must be a member of the circle',
  'une tâche ne naît pas avec un payeur hors du cercle'
);

select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by, paid_by)
    values ('47000000-0000-0000-0000-000000000001', 'Taxi', 'depense',
            '27000000-0000-0000-0000-0000000000b2', '27000000-0000-0000-0000-0000000000b2')$$,
  'une tâche peut naître avec un payeur du cercle'
);

-- 8. Retirer le payeur reste possible.
select lives_ok(
  $$update public.tasks set paid_by = null
     where id = '57000000-0000-0000-0000-000000000001'$$,
  'le payeur peut être retiré'
);

-- 9. Zoé, hors du cercle, ne voit pas la tâche : rien n'est modifié (RLS).
set local request.jwt.claims = '{"sub":"27000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000d4'
 where id = '57000000-0000-0000-0000-000000000001';

reset role;
-- Sans compte : on retire aussi le jeton de Zoé, sinon auth.uid() la désigne
-- encore et le trigger la traite comme un appelant hors du cercle (#117).
set local request.jwt.claims = '';

select is(
  (select paid_by from public.tasks where id = '57000000-0000-0000-0000-000000000001'),
  null::uuid,
  'un profil hors du cercle ne pose pas de payeur'
);

-- 10. Sans compte (seed, Edge Function), la règle tient aussi.
select throws_ok(
  $$update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000d4'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', 'payer must be a member of the circle',
  'un appel serveur ne pose pas de payeur hors du cercle'
);

-- 10 bis. Déplacer une dépense vers une autre personne aidée revérifie le
-- payeur : Paul, payeur valable pour Rose, n'est pas du cercle de Jean.
update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000a1'
 where id = '57000000-0000-0000-0000-000000000001';

select throws_ok(
  $$update public.tasks set care_recipient_id = '47000000-0000-0000-0000-000000000002'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', 'payer must be a member of the circle',
  'changer de personne aidée revérifie le payeur'
);

-- 11. Mia paie, puis quitte le cercle : elle reste payeuse de cette dépense,
-- et la tâche se modifie encore, même en renvoyant le payeur inchangé.
update public.tasks set paid_by = '27000000-0000-0000-0000-0000000000b2'
 where id = '57000000-0000-0000-0000-000000000001';

delete from public.circle_members
 where care_recipient_id = '47000000-0000-0000-0000-000000000001'
   and profile_id = '27000000-0000-0000-0000-0000000000b2';

select lives_ok(
  $$update public.tasks set note = 'Réglé en espèces', paid_by = '27000000-0000-0000-0000-0000000000b2'
     where id = '57000000-0000-0000-0000-000000000001'$$,
  'un payeur parti du cercle reste le payeur de sa dépense'
);

-- 12. Le profil du payeur disparaît : le payeur s'efface (on delete set null).
delete from auth.users where id = '27000000-0000-0000-0000-0000000000b2';

select is(
  (select paid_by from public.tasks where id = '57000000-0000-0000-0000-000000000001'),
  null::uuid,
  'le payeur s''efface avec son profil'
);

select * from finish();
rollback;
