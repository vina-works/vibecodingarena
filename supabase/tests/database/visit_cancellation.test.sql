-- Tests pgTAP de l'annulation d'une visite par la personne aidée (#36, AIN-06).
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(27);

-- Bob, aidant principal de Lucien, et auteur de la visite ; Carl, membre du
-- cercle de Lucien ; Fred, un compte sans lien ; Lucien, le compte Aîné de Lucien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('17000000-0000-0000-0000-0000000000b2', 'bob-annul@example.test', '{"display_name":"Bob"}'),
  ('17000000-0000-0000-0000-0000000000c3', 'carl-annul@example.test', '{"display_name":"Carl"}'),
  ('17000000-0000-0000-0000-0000000000f6', 'fred-annul@example.test', '{"display_name":"Fred"}'),
  ('17000000-0000-0000-0000-0000000000a7', 'lucien-annul@example.test', '{"display_name":"Lucien"}'),
  ('17000000-0000-0000-0000-0000000000a8', 'mireille-annul@example.test', '{"display_name":"Mireille"}');

insert into public.care_recipients (id, full_name, created_by, ehpad_id, account_id) values
  ('47000000-0000-0000-0000-000000000001', 'Lucien', '17000000-0000-0000-0000-0000000000b2', null,
   '17000000-0000-0000-0000-0000000000a7'),
  ('47000000-0000-0000-0000-000000000002', 'Mireille', '17000000-0000-0000-0000-0000000000b2', null,
   '17000000-0000-0000-0000-0000000000a8');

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

-- Une visite à venir, acceptée, mais dont l'activité a été annulée.
insert into public.activities (id, title, starts_at, ends_at, theme, type, care_recipient_id, created_by, cancelled_at) values
  ('37000000-0000-0000-0000-000000000003', 'Visite de Bob', now() + interval '5 days',
   now() + interval '5 days 1 hour', 'Visite', 'visite',
   '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000b2', now());
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('57000000-0000-0000-0000-000000000003', '37000000-0000-0000-0000-000000000003',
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
  '22023', 'Cette visite n''a pas été acceptée.',
  'une visite non acceptée ne s''annule pas'
);

-- 4. Une activité ordinaire ne s'annule pas par cette porte.
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000001')$$,
  '22023', 'Seule une visite peut être annulée ici.',
  'une activité ordinaire ne s''annule pas comme une visite'
);

-- 5. Une visite déjà passée ne s'annule pas.
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000002')$$,
  '22023', 'Cette visite est déjà passée.',
  'une visite passée ne s''annule pas'
);

-- 5 bis. Une visite dont l'activité a été annulée n'existe plus.
select throws_ok(
  $$select public.cancel_visit('57000000-0000-0000-0000-000000000003')$$,
  'P0002', 'Cette visite n''existe plus.',
  'une visite dont l''activité est annulée n''existe plus'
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

-- Un autre compte Aîné, lié à une autre fiche, n'annule pas non plus : le refus
-- ne tient pas seulement à l'absence de fiche liée.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a8","role":"authenticated"}';
select throws_ok(
  format($$select public.cancel_visit(%L)$$,
    (select r.id from public.registrations r join visit_ids v on v.activity_id = r.activity_id where v.label = 'une')),
  'P0002', null,
  'Mireille, aînée d''une autre fiche, n''annule pas la visite de Lucien'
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

-- 8. Sans accès actif (essai fini, abonnement annulé : #260), Lucien n'annule
--    rien non plus : la fonction contourne la RLS, elle vérifie l'accès elle-même.
reset role;
create temp table closed_access as
  select r.id as registration_id, s.trial_ends_at, s.status
    from public.registrations r
    join visit_ids v on v.activity_id = r.activity_id and v.label = 'une'
    join public.subscriptions s on s.care_recipient_id = r.care_recipient_id;
grant all on closed_access to authenticated;
update public.subscriptions set trial_ends_at = now() - interval '1 day', status = 'canceled'
  where care_recipient_id = '47000000-0000-0000-0000-000000000001';

set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
select throws_ok(
  format($$select public.cancel_visit(%L)$$, (select registration_id from closed_access)),
  '42501', 'Votre accès est suspendu.',
  'sans accès actif, Lucien n''annule pas sa visite'
);

reset role;
select is(
  (select r.status::text from public.registrations r where r.id = (select registration_id from closed_access)),
  'acceptee',
  'le refus faute d''accès laisse la visite acceptée'
);
update public.subscriptions set trial_ends_at = (select trial_ends_at from closed_access limit 1),
  status = (select status from closed_access limit 1)
  where care_recipient_id = '47000000-0000-0000-0000-000000000001';

-- 9. Lucien annule sa visite : la ligne reste, avec qui et quand.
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
  (select r.cancelled_at = now() from public.registrations r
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

-- 10. Un second appel ne change rien et ne rend pas d'erreur.
create temp table first_cancel as
  select r.cancelled_at from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une';
grant all on first_cancel to authenticated;

reset role;
update public.registrations set cancelled_at = now() - interval '1 hour'
  where id = (select registration_id from closed_access);
update first_cancel set cancelled_at = now() - interval '1 hour';
set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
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

-- 11. La visite annulée disparaît de la lecture « à venir » du cercle comme de
--     l'agenda : l'inscription est refusee.
select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'une' and r.status = 'acceptee'),
  0,
  'plus aucune inscription acceptée pour la visite annulée'
);

-- 12. La forme : une trace n'existe que sur une inscription refusee, et un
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
