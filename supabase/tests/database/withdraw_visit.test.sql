-- Tests pgTAP du retrait d'une visite par son auteur (#36).
-- Lancer : npx supabase test db
begin;
select plan(14);

-- Bob, aidant principal de Lucien et auteur des visites ; Carl, membre du cercle ;
-- Fred, un compte sans lien ; Lucien, le compte Aîné de Lucien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('18000000-0000-0000-0000-0000000000b2', 'bob-retrait@example.test', '{"display_name":"Bob"}'),
  ('18000000-0000-0000-0000-0000000000c3', 'carl-retrait@example.test', '{"display_name":"Carl"}'),
  ('18000000-0000-0000-0000-0000000000f6', 'fred-retrait@example.test', '{"display_name":"Fred"}'),
  ('18000000-0000-0000-0000-0000000000a7', 'lucien-retrait@example.test', '{"display_name":"Lucien"}');
insert into public.care_recipients (id, full_name, created_by, ehpad_id, account_id) values
  ('48000000-0000-0000-0000-000000000001', 'Lucien', '18000000-0000-0000-0000-0000000000b2', null,
   '18000000-0000-0000-0000-0000000000a7');
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000b2', 'principal', now()),
  ('48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000c3', 'membre', now());

create temp table visit_ids (label text primary key, activity_id uuid);
grant all on visit_ids to authenticated, anon;

set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
insert into visit_ids select 'une', public.propose_visit('48000000-0000-0000-0000-000000000001',
  now() + interval '2 days', now() + interval '2 days 1 hour', '');
insert into visit_ids select 'deux', public.propose_visit('48000000-0000-0000-0000-000000000001',
  now() + interval '4 days', now() + interval '4 days 1 hour', '');

-- Un autre membre du cercle, et un compte sans lien, ne retirent pas la visite de Bob.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  'P0002', 'Cette visite n''existe plus.', 'Carl ne retire pas la visite de Bob');
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select throws_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  'P0002', 'Cette visite n''existe plus.', 'un compte sans lien ne retire rien');
-- La personne aidée n'est pas l'auteur : elle refuse ou annule, elle ne retire pas.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
select throws_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  'P0002', 'Cette visite n''existe plus.', 'Lucien ne retire pas la visite de Bob');
set local role anon;
select throws_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  '42501', null, 'un visiteur anonyme ne retire rien');

-- Bob retire sa visite encore en attente.
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  'Bob retire sa visite en attente');
reset role;
select isnt(
  (select cancelled_at from public.activities where id = (select activity_id from visit_ids where label = 'une')),
  null, 'l''activité est annulée, pas supprimée');
select is(
  (select count(*)::int from public.registrations where activity_id = (select activity_id from visit_ids where label = 'une')),
  1, 'l''inscription reste');
select is(
  (select r.status::text from public.registrations r where r.activity_id = (select activity_id from visit_ids where label = 'une')),
  'refusee', 'l''inscription passe en refusee');
select is(
  (select r.cancelled_by from public.registrations r where r.activity_id = (select activity_id from visit_ids where label = 'une')),
  '18000000-0000-0000-0000-0000000000b2'::uuid, 'la trace dit que Bob a retiré la visite');

-- Lucien, qui avait encore la proposition affichée, répond « Oui » après le retrait.
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
update public.registrations set status = 'acceptee'
  where activity_id = (select activity_id from visit_ids where label = 'une');
reset role;
select is(
  (select r.status::text from public.registrations r where r.activity_id = (select activity_id from visit_ids where label = 'une')),
  'refusee', 'une réponse tardive ne rend pas acceptée une visite retirée');

-- Un second appel ne change rien : la date d'origine reste.
create temp table first_date as
  select cancelled_at from public.activities where id = (select activity_id from visit_ids where label = 'une');
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'une')),
  'un second retrait ne lève rien');
reset role;
select is(
  (select cancelled_at from public.activities where id = (select activity_id from visit_ids where label = 'une')),
  (select cancelled_at from first_date), 'la date du premier retrait reste');

-- Une visite acceptée ne se retire plus : c'est à Lucien de l'annuler.
update public.registrations set status = 'acceptee'
  where activity_id = (select activity_id from visit_ids where label = 'deux');
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  format($$select public.withdraw_visit(%L)$$, (select activity_id from visit_ids where label = 'deux')),
  '22023', 'La personne a déjà répondu à cette visite.', 'une visite acceptée ne se retire pas');

-- Pas de contournement : l'update direct de l'activité reste refusé à Bob.
reset role;
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
update public.activities set cancelled_at = null
  where id = (select activity_id from visit_ids where label = 'une');
reset role;
select isnt(
  (select cancelled_at from public.activities where id = (select activity_id from visit_ids where label = 'une')),
  null, 'l''update direct ne rouvre pas la visite retirée');

select * from finish();
rollback;
