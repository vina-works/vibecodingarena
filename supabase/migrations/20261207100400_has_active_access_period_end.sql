-- Borne has_active_access sur current_period_end : si un webhook Stripe
-- d'expiration se perd, une période dépassée ferme l'accès, tout en restant
-- compatible avec les lignes sans current_period_end.
create or replace function public.has_active_access(p_care_recipient_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select
        (s.trial_ends_at > now())
        or (
          s.status in ('active', 'trialing')
          and (s.current_period_end is null or s.current_period_end > now())
        )
      from public.subscriptions s
      where s.care_recipient_id = p_care_recipient_id
    ),
    false
  );
$$;
