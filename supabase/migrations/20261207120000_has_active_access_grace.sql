-- Délai de grâce d'un jour sur current_period_end dans has_active_access.
--
-- 20261207100400 ferme l'accès dès que current_period_end est dépassée. Or, à
-- chaque renouvellement, Stripe renvoie la nouvelle période par webhook un peu
-- après la limite : pendant ce délai, une famille à jour perdait l'accès et ses
-- écritures étaient bloquées (20261206180000). Un jour de marge couvre ce
-- retard, et ferme quand même l'accès si un webhook d'expiration se perd.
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
          and (
            s.current_period_end is null
            or s.current_period_end + interval '1 day' > now()
          )
        )
      from public.subscriptions s
      where s.care_recipient_id = p_care_recipient_id
    ),
    false
  );
$$;
