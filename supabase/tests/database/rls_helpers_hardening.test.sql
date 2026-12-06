-- Tests pgTAP du durcissement des helpers RLS (#158, #260) :
-- 1. shares_circle_with ne compte jamais un invité en attente (joined_at null),
--    dans aucun sens, en cohérence avec profiles_select_circle et
--    can_read_profile_photo.
-- 2. mark_registration_attendance respecte registrations_require_active_access :
--    un membre du cercle ou le compte Aîné lié ne peut pas pointer via sa
--    propre structure quand le foyer est bloqué par #260, tandis qu'une
--    structure externe garde son droit de pointage.
-- Lancer : npx supabase test db
begin;
select plan(13);

insert into auth.users (id, email, raw_user_meta_data) values
  ('19000000-0000-0000-0000-0000000000a1', 'paul-hard@example.test', '{"display_name":"Paul"}'),
  ('19000000-0000-0000-0000-0000000000b2', 'mia-hard@example.test', '{"display_name":"Mia"}'),
  ('19000000-0000-0000-0000-0000000000c3', 'ivan-hard@example.test', '{"display_name":"Ivan"}'),
  ('19000000-0000-0000-0000-0000000000d4', 'rose-hard@example.test', '{"display_name":"Rose"}'),
  ('19000000-0000-0000-0000-0000000000e5', 'samir-hard@example.test', '{"display_name":"Samir"}');

insert into public.organizations (id, name, type, address) values
  ('29000000-0000-0000-0000-000000000001', 'Club de Paul', 'association', '1 rue des Lilas, Lille'),
  ('29000000-0000-0000-0000-000000000002', 'Club de Rose', 'association', '2 rue des Lilas, Lille'),
  ('29000000-0000-0000-0000-000000000003', 'Club de Samir', 'association', '3 rue des Lilas, Lille');

insert into public.organization_staff (profile_id, organization_id) values
  ('19000000-0000-0000-0000-0000000000a1', '29000000-0000-0000-0000-000000000001'),
  ('19000000-0000-0000-0000-0000000000d4', '29000000-0000-0000-0000-000000000002'),
  ('19000000-0000-0000-0000-0000000000e5', '29000000-0000-0000-0000-000000000003');

insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('49000000-0000-0000-0000-000000000001', 'Rose',
   '19000000-0000-0000-0000-0000000000a1', '19000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000c3', 'membre', null);

insert into storage.objects (bucket_id, name) values
  ('profile-photos', '19000000-0000-0000-0000-0000000000a1/photo.jpg'),
  ('profile-photos', '19000000-0000-0000-0000-0000000000c3/photo.jpg');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('39000000-0000-0000-0000-000000000001', '29000000-0000-0000-0000-000000000001', 'Atelier Paul',
   now() + interval '1 day', now() + interval '1 day 2 hours', 'Salle 1', 10, 'Jeux'),
  ('39000000-0000-0000-0000-000000000002', '29000000-0000-0000-0000-000000000002', 'Atelier Rose',
   now() + interval '2 days', now() + interval '2 days 2 hours', 'Salle 2', 10, 'Jeux'),
  ('39000000-0000-0000-0000-000000000003', '29000000-0000-0000-0000-000000000003', 'Atelier Samir',
   now() + interval '3 days', now() + interval '3 days 2 hours', 'Salle 3', 10, 'Jeux');

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('59000000-0000-0000-0000-000000000001', '39000000-0000-0000-0000-000000000001',
   '49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'acceptee'),
  ('59000000-0000-0000-0000-000000000002', '39000000-0000-0000-0000-000000000002',
   '49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'acceptee'),
  ('59000000-0000-0000-0000-000000000003', '39000000-0000-0000-0000-000000000003',
   '49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'acceptee');

set local role authenticated;

-- 1. Ivan (invité en attente) ne partage le cercle avec personne.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select ok(not public.shares_circle_with('19000000-0000-0000-0000-0000000000a1'),
  'shares_circle_with refuse un invité en attente envers le créateur');
select ok(not public.shares_circle_with('19000000-0000-0000-0000-0000000000b2'),
  'shares_circle_with refuse un invité en attente envers un membre accepté');
select is((select count(*)::int from public.profiles
            where id in ('19000000-0000-0000-0000-0000000000a1', '19000000-0000-0000-0000-0000000000b2')),
  0, 'un invité en attente ne lit pas le profil des membres du cercle');
select is((select count(*)::int from storage.objects
            where bucket_id = 'profile-photos' and name like '19000000-0000-0000-0000-0000000000a1/%'),
  0, 'un invité en attente ne lit pas la photo du créateur');

-- 2. Mia (membre acceptée) partage le cercle avec Paul, pas avec Ivan en attente.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select ok(public.shares_circle_with('19000000-0000-0000-0000-0000000000a1'),
  'shares_circle_with accepte deux membres ayant rejoint le cercle');
select ok(not public.shares_circle_with('19000000-0000-0000-0000-0000000000c3'),
  'shares_circle_with ne compte pas un invité en attente vu depuis un membre');
select is((select count(*)::int from public.profiles
            where id = '19000000-0000-0000-0000-0000000000c3'),
  0, 'un membre accepté ne lit pas le profil d''un invité en attente');
select is((select count(*)::int from storage.objects
            where bucket_id = 'profile-photos' and name like '19000000-0000-0000-0000-0000000000c3/%'),
  0, 'un membre accepté ne lit pas la photo d''un invité en attente');

-- 3. Essai actif : Paul (membre + personnel) et Samir (externe) peuvent pointer.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$select public.mark_registration_attendance('59000000-0000-0000-0000-000000000001', 'venu', null)$$,
  'essai actif : Paul pointe sur son atelier'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select lives_ok(
  $$select public.mark_registration_attendance('59000000-0000-0000-0000-000000000003', 'venu', null)$$,
  'essai actif : Samir pointe sur son atelier'
);

-- 4. Essai expiré (#260) : Paul et Rose (compte Aîné lié) ne pointent plus, Samir si.
reset role;
update public.subscriptions set trial_ends_at = now() - interval '1 second'
  where care_recipient_id = '49000000-0000-0000-0000-000000000001';
set local role authenticated;

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.mark_registration_attendance('59000000-0000-0000-0000-000000000001', 'pas_venu', null)$$,
  '42501', null,
  'foyer bloqué : un membre du cercle ne pointe plus via sa structure'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.mark_registration_attendance('59000000-0000-0000-0000-000000000002', 'venu', null)$$,
  '42501', null,
  'foyer bloqué : le compte Aîné lié ne pointe plus via sa structure'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select lives_ok(
  $$select public.mark_registration_attendance('59000000-0000-0000-0000-000000000003', 'pas_venu', 'Absent')$$,
  'foyer bloqué : une structure externe garde son droit de pointage'
);

select * from finish();
rollback;
