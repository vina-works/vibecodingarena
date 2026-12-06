-- Tests pgTAP de has_active_access() avec current_period_end
-- (migration 20261207100400_has_active_access_period_end.sql).
-- Lancer : npx supabase test db
begin;
select plan(10);

insert into auth.users (id, email, raw_user_meta_data) values
  ('16040000-0000-0000-0000-0000000000a1', 'aidant-period@example.test', '{"display_name":"Aidant"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('46040000-0000-0000-0000-000000000001', 'Marcel', '16040000-0000-0000-0000-0000000000a1');

create or replace function pg_temp.access_for_period(
  p_trial timestamptz,
  p_status text,
  p_period_end timestamptz
)
returns boolean
language plpgsql
as $$
begin
  update public.subscriptions
    set trial_ends_at = p_trial,
        status = p_status,
        current_period_end = p_period_end
    where care_recipient_id = '46040000-0000-0000-0000-000000000001';
  return public.has_active_access('46040000-0000-0000-0000-000000000001');
end;
$$;

-- Délai de grâce d'un jour : Stripe renvoie la nouvelle current_period_end par
-- webhook un peu après la limite de la période, sans que l'accès se ferme pour
-- une famille à jour (migration 20261207120000_has_active_access_grace.sql).
select is(
  pg_temp.access_for_period(now() - interval '1 day', 'active', now() - interval '1 minute'),
  true,
  'active dont la période vient de finir garde l''accès pendant le délai de grâce'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'trialing', now() - interval '1 minute'),
  true,
  'trialing dont la période vient de finir garde l''accès pendant le délai de grâce'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'active', now() - interval '23 hours'),
  true,
  'active reste ouvert juste avant la fin du délai de grâce'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'active', now() - interval '2 days'),
  false,
  'active avec current_period_end dépassée de 2 jours et essai expiré ferme l''accès'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'trialing', now() - interval '2 days'),
  false,
  'trialing avec current_period_end dépassée de 2 jours et essai expiré ferme l''accès'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'active', now() + interval '1 day'),
  true,
  'active avec current_period_end future ouvre l''accès'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'trialing', now() + interval '1 day'),
  true,
  'trialing avec current_period_end future ouvre l''accès'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'active', null),
  true,
  'active avec current_period_end null reste compatible et ouvre l''accès'
);

select is(
  pg_temp.access_for_period(now() - interval '1 day', 'trialing', null),
  true,
  'trialing avec current_period_end null reste compatible et ouvre l''accès'
);

select is(
  pg_temp.access_for_period(now() + interval '1 day', 'active', now() - interval '1 minute'),
  true,
  'essai encore en cours garde l''accès même si current_period_end est dépassée'
);

select * from finish();
rollback;
