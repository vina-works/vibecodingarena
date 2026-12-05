-- Tests pgTAP de la migration 20261205260000_activity_accessibility_and_cancel.sql (#129).
-- Une structure choisit step_free, companion_welcome et peut modifier ou annuler
-- sa propre activité, jamais celle d'une autre structure.
begin;
select plan(6);

insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'alice-acc@example.test', '{"display_name":"Alice"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'dave-acc@example.test', '{"display_name":"Dave"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'bob-acc@example.test', '{"display_name":"Bob"}');

insert into public.organizations (id, name, type, address) values
  ('26000000-0000-0000-0000-000000000001', 'CCAS Lyon 3e', 'ccas', '1 rue Duguesclin, Lyon'),
  ('26000000-0000-0000-0000-000000000002', 'Club des Saules', 'association', '2 rue des Saules, Lens');

insert into public.organization_staff (profile_id, organization_id) values
  ('16000000-0000-0000-0000-0000000000a1', '26000000-0000-0000-0000-000000000001'),
  ('16000000-0000-0000-0000-0000000000d4', '26000000-0000-0000-0000-000000000002');

-- 1. Alice crée une activité avec plain-pied et accompagnant désactivé.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme, step_free, companion_welcome)
    values ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001',
            'Thé dansant', '2027-05-10 15:00:00+02', '2027-05-10 17:00:00+02',
            'Salle des fêtes', 40, 'Sortie', true, false)$$,
  'Alice crée une activité avec step_free et companion_welcome'
);

select is(
  (select step_free || '|' || companion_welcome || '|' || (cancelled_at is null)
   from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  'true|false|true',
  'step_free et companion_welcome sont enregistrés, cancelled_at est nul'
);

-- 2. Dave (autre structure) et Bob (famille) ne modifient ni n'annulent l'activité d'Alice.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
update public.activities
  set cancelled_at = now(), title = 'Piraté'
  where id = '36000000-0000-0000-0000-000000000001';

select is(
  (select title || '|' || (cancelled_at is null)
   from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  'Thé dansant|true',
  'une autre structure ne modifie ni n''annule l''activité d''Alice'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
update public.activities
  set step_free = false, cancelled_at = now()
  where id = '36000000-0000-0000-0000-000000000001';

select is(
  (select step_free || '|' || (cancelled_at is null)
   from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  'true|true',
  'un compte famille ne modifie pas une activité'
);

-- 3. Alice modifie et annule sa propre activité.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$update public.activities
    set companion_welcome = true, cancelled_at = '2027-05-09 10:00:00+02'
    where id = '36000000-0000-0000-0000-000000000001'$$,
  'Alice met à jour companion_welcome et cancelled_at sur son activité'
);

select is(
  (select companion_welcome || '|' || (cancelled_at is not null)
   from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  'true|true',
  'companion_welcome et cancelled_at sont bien enregistrés'
);

select * from finish();
rollback;
