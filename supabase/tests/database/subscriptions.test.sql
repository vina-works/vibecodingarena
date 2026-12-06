-- Tests pgTAP de l'abonnement (migration 20261206160000_subscriptions.sql, #256) :
-- la table subscriptions, sa lecture par le cercle et le compte Aîné lié, aucune
-- écriture par l'API, l'essai de 14 jours posé à la création de la personne aidée
-- et has_active_access().
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(45);

-- Paula, aidante principale d'Éliane ; Marc, membre du cercle ; Ines, invitée qui
-- n'a pas accepté ; Éliane, le compte Aîné ; Oscar, compte extérieur, créateur
-- de Gaston.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'paula-abo@example.test', '{"display_name":"Paula"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'marc-abo@example.test', '{"display_name":"Marc"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'oscar-abo@example.test', '{"display_name":"Oscar"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'eliane-abo@example.test', '{"display_name":"Eliane"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'ines-abo@example.test', '{"display_name":"Ines"}');

-- En superutilisateur : la fiche d'Éliane (liée à son compte) et de Gaston.
insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('46000000-0000-0000-0000-000000000001', 'Éliane', '16000000-0000-0000-0000-0000000000a1', '16000000-0000-0000-0000-0000000000d4'),
  ('46000000-0000-0000-0000-000000000002', 'Gaston', '16000000-0000-0000-0000-0000000000c3', null);

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'membre', now());
insert into public.circle_members (care_recipient_id, profile_id, role) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000e5', 'membre');

-- 1. Le schéma.
select has_table('public', 'subscriptions', 'La table subscriptions existe');

select has_column('public', 'subscriptions', 'care_recipient_id', 'subscriptions a care_recipient_id');
select has_column('public', 'subscriptions', 'stripe_customer_id', 'subscriptions a stripe_customer_id');
select has_column('public', 'subscriptions', 'stripe_subscription_id', 'subscriptions a stripe_subscription_id');
select has_column('public', 'subscriptions', 'status', 'subscriptions a status');
select has_column('public', 'subscriptions', 'trial_ends_at', 'subscriptions a trial_ends_at');
select has_column('public', 'subscriptions', 'current_period_end', 'subscriptions a current_period_end');
select has_column('public', 'subscriptions', 'updated_at', 'subscriptions a updated_at');

select col_is_unique(
  'public', 'subscriptions', array['care_recipient_id'],
  'Un abonnement par personne aidée'
);

select fk_ok(
  'public', 'subscriptions', 'care_recipient_id',
  'public', 'care_recipients', 'id',
  'care_recipient_id renvoie à une personne aidée'
);

select ok(
  (select relrowsecurity from pg_class where oid = 'public.subscriptions'::regclass),
  'La RLS est activée sur subscriptions'
);

-- 2. L'essai de 14 jours est posé à la création de la personne aidée, sans carte.
select is(
  (select count(*)::int from public.subscriptions
    where care_recipient_id in ('46000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000002')),
  2,
  'Chaque personne aidée créée a son abonnement'
);

select is(
  (select status from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  null,
  'L''essai démarre sans abonnement Stripe : status vide'
);

select is(
  (select stripe_customer_id from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  null,
  'L''essai démarre sans client Stripe'
);

select ok(
  (select trial_ends_at between now() + interval '14 days' - interval '1 minute'
                            and now() + interval '14 days' + interval '1 minute'
     from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  'L''essai dure 14 jours à partir de la création'
);

select ok(
  public.has_active_access('46000000-0000-0000-0000-000000000001'),
  'Une personne aidée qui vient d''être créée a l''accès'
);

-- 3. Les valeurs de status sont celles de Stripe, rien d'autre.
select lives_ok(
  $$update public.subscriptions set status = 'past_due'
    where care_recipient_id = '46000000-0000-0000-0000-000000000002'$$,
  'Un status de Stripe est accepté'
);

select throws_ok(
  $$update public.subscriptions set status = 'gratuit'
    where care_recipient_id = '46000000-0000-0000-0000-000000000002'$$,
  '23514', null,
  'Un status inconnu est refusé'
);

-- 4. has_active_access : les cas limites, en superutilisateur.
-- Gaston sert de banc d'essai : on réécrit son abonnement cas par cas.
create temp table access_case (
  label text, trial_ends_at timestamptz, status text, expected boolean
) on commit drop;
insert into access_case values
  ('essai en cours, sans status',   now() + interval '1 day',  null,        true),
  ('essai fini, sans status',       now() - interval '1 second', null,      false),
  ('essai sans date, sans status',  null,                      null,        false),
  ('essai en cours, canceled',      now() + interval '1 day',  'canceled',  true),
  ('essai fini, active',            now() - interval '1 day',  'active',    true),
  ('essai fini, trialing',          now() - interval '1 day',  'trialing',  true),
  ('essai fini, past_due',          now() - interval '1 day',  'past_due',  false),
  ('essai fini, canceled',          now() - interval '1 day',  'canceled',  false),
  ('essai fini, unpaid',            now() - interval '1 day',  'unpaid',    false),
  ('essai fini, incomplete',        now() - interval '1 day',  'incomplete', false),
  ('essai fini, incomplete_expired', now() - interval '1 day', 'incomplete_expired', false),
  ('essai fini, paused',            now() - interval '1 day',  'paused',    false),
  ('essai sans date, active',       null,                      'active',    true),
  ('essai sans date, canceled',     null,                      'canceled',  false);

-- Chaque cas réécrit l'abonnement de Gaston puis appelle la fonction.
create or replace function pg_temp.access_for(p_trial timestamptz, p_status text)
returns boolean
language plpgsql
as $$
begin
  update public.subscriptions
    set trial_ends_at = p_trial, status = p_status
    where care_recipient_id = '46000000-0000-0000-0000-000000000002';
  return public.has_active_access('46000000-0000-0000-0000-000000000002');
end;
$$;

select is(
  (select array_agg(c.label order by c.label)
     from access_case c
    where pg_temp.access_for(c.trial_ends_at, c.status) is distinct from c.expected),
  null,
  'has_active_access donne la bonne réponse pour chaque cas limite'
);

select is(
  public.has_active_access('46000000-0000-0000-0000-0000000000ff'),
  false,
  'Une personne aidée inconnue n''a pas l''accès'
);

select is(
  public.has_active_access(null),
  false,
  'Un identifiant vide n''a pas l''accès'
);

-- Éliane garde l'essai en cours pour la suite ; Gaston repasse en essai fini,
-- sans status, pour vérifier qu'un tiers ne le lit pas.
update public.subscriptions
  set trial_ends_at = now() - interval '1 day', status = null
  where care_recipient_id = '46000000-0000-0000-0000-000000000002';

update public.subscriptions
  set stripe_customer_id = 'cus_test_eliane', stripe_subscription_id = 'sub_test_eliane'
  where care_recipient_id = '46000000-0000-0000-0000-000000000001';

-- 5. Un visiteur anonyme ne lit rien et n'appelle pas la fonction.
set local role anon;

select throws_ok(
  $$select count(*) from public.subscriptions$$,
  '42501', null,
  'anon ne lit pas subscriptions'
);

select throws_ok(
  $$select public.has_active_access('46000000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'anon n''appelle pas has_active_access()'
);

-- 6. Paula, aidante principale : elle lit l'abonnement d'Éliane, pas celui de Gaston.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  1,
  'Paula lit l''abonnement d''Éliane'
);

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  0,
  'Paula ne lit pas l''abonnement de Gaston'
);

select lives_ok(
  $$select id, care_recipient_id, status, trial_ends_at, current_period_end, updated_at
    from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  'Paula lit les colonnes utiles à l''écran'
);

select throws_ok(
  $$select stripe_customer_id from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne lit pas l''identifiant de client Stripe'
);

select throws_ok(
  $$select stripe_subscription_id from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne lit pas l''identifiant d''abonnement Stripe'
);

select ok(
  public.has_active_access('46000000-0000-0000-0000-000000000001'),
  'Paula appelle has_active_access() pour Éliane'
);

-- Aucune écriture par l'API, pas même pour l'aidante principale.
select throws_ok(
  $$insert into public.subscriptions (care_recipient_id, status)
    values ('46000000-0000-0000-0000-000000000002', 'active')$$,
  '42501', null,
  'Paula n''insère pas d''abonnement'
);

select throws_ok(
  $$update public.subscriptions set status = 'active'
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne passe pas l''abonnement d''Éliane en active'
);

select throws_ok(
  $$update public.subscriptions set trial_ends_at = now() + interval '3650 days'
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne rallonge pas l''essai d''Éliane'
);

select throws_ok(
  $$delete from public.subscriptions
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Paula ne supprime pas l''abonnement d''Éliane'
);

-- 7. Marc, membre du cercle : il lit l'abonnement d'Éliane, ne l'écrit pas.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  1,
  'Marc lit l''abonnement d''Éliane'
);

select throws_ok(
  $$update public.subscriptions set status = 'active'
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Marc ne passe pas l''abonnement d''Éliane en active'
);

-- 8. Éliane, le compte Aîné lié : elle lit son abonnement, ne l'écrit pas.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  1,
  'Éliane lit son abonnement'
);

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  0,
  'Éliane ne lit pas l''abonnement de Gaston'
);

select throws_ok(
  $$update public.subscriptions set status = 'active'
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Éliane ne passe pas son abonnement en active'
);

-- 9. Oscar, compte extérieur à Éliane : il lit l'abonnement de Gaston, créé par lui, pas celui d'Éliane.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  0,
  'Oscar ne lit pas l''abonnement d''Éliane'
);

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  1,
  'Oscar lit l''abonnement de Gaston'
);

select throws_ok(
  $$update public.subscriptions set status = 'active', trial_ends_at = now() + interval '1 year'
    where care_recipient_id = '46000000-0000-0000-0000-000000000002'$$,
  '42501', null,
  'Oscar ne réactive pas l''abonnement de Gaston'
);

-- 10. Ines, invitée qui n'a pas accepté : elle ne lit rien.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from public.subscriptions where care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  0,
  'Ines, invitée sans acceptation, ne lit pas l''abonnement d''Éliane'
);

-- 11. Une personne aidée créée par l'API reçoit son essai, sans que le compte
-- ait le droit d'écrire dans la table.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$insert into public.care_recipients (id, full_name, created_by)
    values ('46000000-0000-0000-0000-000000000003', 'Hugo', '16000000-0000-0000-0000-0000000000a1')$$,
  'Paula crée une personne aidée par l''API'
);

select ok(
  (select trial_ends_at > now() + interval '13 days' from public.subscriptions
    where care_recipient_id = '46000000-0000-0000-0000-000000000003'),
  'Hugo a son essai de 14 jours dès sa création'
);

-- La fonction du trigger n'est pas appelable à la main.
select throws_ok(
  $$select public.start_subscription_trial()$$,
  '42501', null,
  'Paula n''appelle pas la fonction qui pose l''essai'
);

select * from finish();
rollback;
