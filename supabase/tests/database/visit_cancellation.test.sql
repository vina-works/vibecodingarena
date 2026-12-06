-- Tests pgTAP de l'annulation d'une visite par la personne aidée (#36, AIN-06).
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(23);

-- Bob, aidant principal de Lucien, et auteur de la visite ; Carl, membre du
-- cercle de Lucien ; Fred, un compte sans lien ; Lucien, le compte Aîné de Lucien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('17000000-0000-0000-0000-0000000000b2', 'bob-annul@example.test', '{"display_name":"Bob"}'),
  ('17000000-0000-0000-0000-0000000000c3', 'carl-annul@example.test', '{"display_name":"Carl"}'),
  ('17000000-0000-0000-0000-0000000000f6', 'fred-annul@example.test', '{"display_name":"Fred"}'),
  ('17000000-0000-0000-0000-0000000000a7', 'lucien-annul@example.test', '{"display_name":"Lucien"}');

insert into public.care_recipients (id, full_name, created_by, ehpad_id, account_id) values
  ('47000000-0000-0000-0000-000000000001', 'Lucien', '17000000-0000-0000-0000-0000000000b2', null,
   '17000000-0000-0000-0000-0000000000a7');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000b2', 'principal', now()),
  ('47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000c3', 'membre', now());

-- Une activité ordinaire de Lucien, déjà acceptée : elle ne s'annule pas par ici.
insert into public.organizations (id, name, type, address) values
  ('27000000-0000-0000-0000-000000000001', 'EHPAD des Tilleuls', 'ehpad', '4 rue des Tilleuls, Lille');
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('37000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', 'Atelier chant',
   now() + interval '3 days', now() + interval '3 days 2 hours', 'Salon', 12, 'Musique');
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('57000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001',
   '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000b2', 'acceptee');

-- Une visite déjà passée, acceptée : insérée par le propriétaire, car la base
-- refuse de proposer une visite dans le passé.
insert into public.activities (id, title, starts_at, ends_at, theme, type, care_recipient_id, created_by) values
  ('37000000-0000-0000-0000-000000000002', 'Visite de Bob', now() - interval '2 days',
   now() - interval '2 days' + interval '1 hour', 'Visite', 'visite',
   '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000b2');
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('57000000-0000-0000-0000-000000000002', '37000000-0000-0000-0000-000000000002',
   '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000b2', 'acceptee');

create temp table visit_ids (label text primary key, activity_id uuid);
grant all on visit_ids to authenticated, anon;

-- 1. Les colonnes de la trace.
select has_column('public', 'registrations', 'cancelled_by', 'registrations a une colonne cancelled_by');
select has_column('public', 'registrations', 'cancelled_at', 'registrations a une colonne cancelled_at');

-- 2. Bob propose deux visites à Lucien ; Lucien accepte la première.
set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
insert into visit_ids
  select 'une', public.propose_visit('47000000-0000-0000-0000-000000000001',
    now() + interval '2 days', now() + interval '2 days 1 hour', '');
insert into visit_ids
  select 'deux', public.propose_visit('47000000-0000-0000-0000-000000000001',
    now() + interval '4 days', now() + interval '4 days 1 hour', '');

set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
update public.registrations r set status = 'acceptee'
  from visit_ids v
  where v.label = 'une' and r.activity_id = v.activity_id;

select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  'acceptee',
  'Lucien a accepté la première visite'
);

-- 3. Une visite encore en attente ne s'annule pas : elle se refuse.
select throws_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'deux')),
  '22023', null,
  'une visite non acceptée ne s''annule pas'
);

-- 4. Une activité ordinaire ne s'annule pas par cette porte.
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000001')$$,
  '22023', null,
  'une activité ordinaire ne s''annule pas comme une visite'
);

-- 5. Une visite déjà passée ne s'annule pas.
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000002')$$,
  '22023', null,
  'une visite passée ne s''annule pas'
);

-- 6. Pas de contournement par l'update direct : Lucien ne réécrit pas une
--    réponse acceptée, et ne pose pas la trace lui-même.
update public.registrations r set status = 'refusee'
  from visit_ids v
  where v.label = 'une' and r.activity_id = v.activity_id;
select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  'acceptee',
  'l''update direct ne défait pas une visite acceptée'
);

select throws_ok(
  format($$update public.registrations set cancelled_by = %L, cancelled_at = now() where id = %L$$,
    '17000000-0000-0000-0000-0000000000a7',
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  '42501', null,
  'la trace de l''annulation ne s''écrit pas à la main'
);

-- 7. Personne d'autre que la personne aidée n'annule sa visite.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'P0002', null,
  'Bob, qui a proposé la visite, ne l''annule pas à la place de Lucien'
);

set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'P0002', null,
  'un membre du cercle n''annule pas la visite de Lucien'
);

set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select throws_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'P0002', null,
  'un compte sans lien n''annule rien'
);

reset role;
select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  'acceptee',
  'les tentatives refusées laissent la visite acceptée'
);

set local role anon;
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000002')$$,
  '42501', null,
  'un visiteur anonyme n''annule rien'
);

-- 8. Lucien annule sa visite : la ligne reste, avec qui et quand.
set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
select lives_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'Lucien annule sa visite acceptée'
);

select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  'refusee',
  'l''inscription passe en refusee'
);

select is(
  (select r.cancelled_by from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  '17000000-0000-0000-0000-0000000000a7'::uuid,
  'la trace garde qui a annulé'
);

select is(
  (select r.cancelled_at is not null and r.cancelled_at <= now() from public.registrations r
    join visit_ids v on v.activity_id = r.activity_id where v.label = 'une'),
  true,
  'la trace garde quand'
);

select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id
    where v.label = 'une' and a.cancelled_at is null),
  1,
  'l''annulation ne supprime ni ne ferme l''activité : elle ne touche que l''inscription'
);

-- 9. Un second appel ne change rien et ne rend pas d'erreur.
create temp table first_cancel as
  select r.cancelled_at from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une';
grant all on first_cancel to authenticated;

select lives_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'annuler deux fois ne rend pas d''erreur'
);
select is(
  (select r.cancelled_at from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une'),
  (select cancelled_at from first_cancel),
  'le second appel ne réécrit pas la trace'
);

-- 10. La visite annulée disparaît de la lecture « à venir » du cercle comme de
--     l'agenda : l'inscription est refusee.
select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une' and r.status = 'acceptee'),
  0,
  'plus aucune inscription acceptée pour la visite annulée'
);

-- 11. La forme : une trace n'existe que sur une inscription refusee, et un
--     auteur d'annulation n'existe pas sans date.
reset role;
select throws_ok(
  $$update public.registrations set cancelled_at = now() where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', null,
  'une inscription acceptée ne porte pas de date d''annulation'
);
select throws_ok(
  $$update public.registrations set cancelled_by = '17000000-0000-0000-0000-0000000000a7'
    where id = '57000000-0000-0000-0000-000000000001'$$,
  '23514', null,
  'un auteur d''annulation ne va pas sans date'
);

select * from finish();
rollback;
