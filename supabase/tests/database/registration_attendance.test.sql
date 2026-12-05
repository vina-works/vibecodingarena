-- Tests pgTAP de la migration 20261205250000_registration_attendance.sql (#128).
-- Une structure pointe « venu » ou « pas_venu » et ajoute un message court aux
-- familles via mark_registration_attendance. Ni la famille ni une autre structure
-- ne peuvent modifier la présence.
begin;
select plan(11);

insert into auth.users (id, email, raw_user_meta_data) values
  ('15000000-0000-0000-0000-0000000000a1', 'alice-att@example.test', '{"display_name":"Alice"}'),
  ('15000000-0000-0000-0000-0000000000b2', 'bob-att@example.test', '{"display_name":"Bob"}'),
  ('15000000-0000-0000-0000-0000000000d4', 'dave-att@example.test', '{"display_name":"Dave"}');

insert into public.organizations (id, name, type, address) values
  ('25000000-0000-0000-0000-000000000001', 'Club des Lilas', 'association', '12 rue Nationale, Lille'),
  ('25000000-0000-0000-0000-000000000002', 'Club des Saules', 'association', '2 rue des Saules, Lens');

insert into public.organization_staff (profile_id, organization_id) values
  ('15000000-0000-0000-0000-0000000000a1', '25000000-0000-0000-0000-000000000001'),
  ('15000000-0000-0000-0000-0000000000d4', '25000000-0000-0000-0000-000000000002');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('35000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', 'Club belote',
   '2027-04-10 14:00:00+01', '2027-04-10 16:00:00+01', 'Foyer', 12, 'Jeux');

insert into public.care_recipients (id, full_name, created_by) values
  ('45000000-0000-0000-0000-000000000001', 'Robert', '15000000-0000-0000-0000-0000000000b2'),
  ('45000000-0000-0000-0000-000000000002', 'Rose', '15000000-0000-0000-0000-0000000000b2');

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('55000000-0000-0000-0000-000000000001', '35000000-0000-0000-0000-000000000001',
   '45000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-0000000000b2', 'acceptee'),
  ('55000000-0000-0000-0000-000000000002', '35000000-0000-0000-0000-000000000001',
   '45000000-0000-0000-0000-000000000002', '15000000-0000-0000-0000-0000000000b2', 'refusee');

-- 1. Anonyme refusé.
set local role anon;
select throws_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'venu', 'Très en forme')$$,
  '42501', null,
  'anon ne pointe pas une présence'
);

-- 2. Autre structure (Dave) refusée.
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'venu', 'Test')$$,
  '42501', null,
  'une autre structure ne pointe pas l''activité d''Alice'
);

-- 3. Famille (Bob) refusée via RPC et via UPDATE direct.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'venu', null)$$,
  '42501', null,
  'la famille n''appelle pas mark_registration_attendance'
);

select throws_ok(
  $$update public.registrations set attendance = 'venu' where id = '55000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'la famille ne modifie pas attendance directement'
);

-- 4. Organisatrice Alice : refus sur inscription refusée et valeur invalide.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000002', 'pas_venu', null)$$,
  '42501', null,
  'on ne pointe pas une inscription refusée'
);

select throws_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'absent', null)$$,
  '22023', null,
  'une valeur de présence invalide est refusée'
);

-- 5. Alice pointe Robert comme venu avec un message.
select lives_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'venu', '  Robert a adoré la belote  ')$$,
  'Alice pointe Robert comme venu avec message'
);

select is(
  (select attendance from public.registrations where id = '55000000-0000-0000-0000-000000000001'),
  'venu',
  'attendance vaut venu'
);

select is(
  (select attendance_note from public.registrations where id = '55000000-0000-0000-0000-000000000001'),
  'Robert a adoré la belote',
  'attendance_note est nettoyé et enregistré'
);

-- 6. Alice corrige en pas_venu avec note vide -> note repasse à null, Bob la lit.
select lives_ok(
  $$select public.mark_registration_attendance('55000000-0000-0000-0000-000000000001', 'pas_venu', '   ')$$,
  'Alice corrige la présence avec note vide'
);

set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select attendance || '|' || coalesce(attendance_note, 'null')
   from public.registrations
   where id = '55000000-0000-0000-0000-000000000001'),
  'pas_venu|null',
  'la famille lit la présence mise à jour et la note remise à null'
);

select * from finish();
rollback;
