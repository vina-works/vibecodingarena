-- Tests pgTAP du verrouillage de care_recipients.ehpad_id :
-- un membre du cercle ne peut plus modifier ehpad_id par UPDATE direct,
-- mais peut détacher la fiche via detach_care_recipient_ehpad() avec accès actif.
-- Lancer : npx supabase test db
begin;
select plan(9);

insert into auth.users (id, email, raw_user_meta_data) values
  ('19000000-0000-0000-0000-0000000000a1', 'paula-ehpad@example.test', '{"display_name":"Paula"}'),
  ('19000000-0000-0000-0000-0000000000b2', 'marc-ehpad@example.test', '{"display_name":"Marc"}'),
  ('19000000-0000-0000-0000-0000000000c3', 'samir-ehpad@example.test', '{"display_name":"Samir"}');

insert into public.organizations (id, name, type, address) values
  ('29000000-0000-0000-0000-000000000001', 'EHPAD Actuel', 'ehpad', '1 rue des Tests, Arras'),
  ('29000000-0000-0000-0000-000000000002', 'EHPAD Tiers', 'ehpad', '2 rue des Tests, Arras');

insert into public.organization_staff (profile_id, organization_id) values
  ('19000000-0000-0000-0000-0000000000c3', '29000000-0000-0000-0000-000000000001');

insert into public.care_recipients (id, full_name, ehpad_id, created_by) values
  ('49000000-0000-0000-0000-000000000001', 'Éliane', '29000000-0000-0000-0000-000000000001',
   '19000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000b2', 'membre', now());

-- 1. UPDATE direct sur ehpad_id refusé (42501) pour le principal et le membre.
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$update public.care_recipients set ehpad_id = '29000000-0000-0000-0000-000000000002'
    where id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'Paula ne rattache pas la fiche à un EHPAD tiers par UPDATE direct'
);
select throws_ok(
  $$update public.care_recipients set ehpad_id = null
    where id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'Paula ne met pas ehpad_id à null par UPDATE direct'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$update public.care_recipients set ehpad_id = '29000000-0000-0000-0000-000000000002'
    where id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'Marc ne rattache pas la fiche à un EHPAD tiers par UPDATE direct'
);

-- Les autres colonnes restent modifiables par le cercle.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$update public.care_recipients set full_name = 'Éliane M.'
    where id = '49000000-0000-0000-0000-000000000001'$$,
  'Paula peut toujours modifier full_name'
);

-- 2. Un tiers hors cercle et anon ne peuvent pas détacher.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$select public.detach_care_recipient_ehpad('49000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'Samir (hors cercle) ne peut pas détacher la fiche'
);

set local role anon;
set local request.jwt.claims = '';
select throws_ok(
  $$select public.detach_care_recipient_ehpad('49000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'anon ne peut pas appeler detach_care_recipient_ehpad'
);

-- 3. Avec accès actif, Paula détache via detach_care_recipient_ehpad().
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$select public.detach_care_recipient_ehpad('49000000-0000-0000-0000-000000000001')$$,
  'Paula détache la fiche via detach_care_recipient_ehpad avec accès actif'
);
select is(
  (select ehpad_id from public.care_recipients where id = '49000000-0000-0000-0000-000000000001'),
  null,
  'ehpad_id vaut bien null après détachement'
);

-- 4. Sans accès actif, detach_care_recipient_ehpad() est refusé (42501).
reset role;
set local request.jwt.claims = '';
update public.care_recipients set ehpad_id = '29000000-0000-0000-0000-000000000001'
  where id = '49000000-0000-0000-0000-000000000001';
update public.subscriptions set trial_ends_at = now() - interval '1 second'
  where care_recipient_id = '49000000-0000-0000-0000-000000000001';

set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.detach_care_recipient_ehpad('49000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'Paula ne peut pas détacher sans accès actif'
);

select * from finish();
rollback;
