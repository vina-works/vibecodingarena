-- #256 : l'abonnement par personne aidée (paywall Stripe).
--
-- Décision de Terence : un abonnement par personne aidée, payé par l'aidant
-- principal, qui ouvre le cercle (app Famille) et le compte Aîné. Essai de
-- 14 jours, puis blocage. L'état vit en base pour que la RLS puisse s'y appuyer
-- (règle 7 : le front n'est jamais la seule barrière).
--
-- Ce que fait cette migration : la table, sa lecture, l'essai posé à la
-- création de la personne aidée, et la fonction qui dit si l'accès est ouvert.
-- Elle ne bloque encore aucune table du cercle (ticket à part), et rien n'appelle
-- Stripe (#258 : seule la clé service du webhook écrit ici).
--
-- Deux hypothèses de travail, en attendant les réponses de Terence sur #256,
-- faciles à changer, chacune en un seul endroit :
--   1. L'essai démarre à la création de la personne aidée, sans carte
--      (start_subscription_trial, § 3).
--   2. Seuls `active` et `trialing` donnent l'accès : un `past_due` ne le garde
--      pas (has_active_access, § 4).

-- 1. La table. Une ligne par personne aidée, créée avec l'essai.
--    status vaut null tant qu'aucun abonnement Stripe n'existe (essai sans carte) ;
--    ensuite ce sont les valeurs de Stripe. Seuls des identifiants Stripe sont
--    stockés, jamais de donnée de carte.
--    La personne aidée est la seule clé : une table appartient à une feature, et
--    la clé étrangère passe par le nom de la table (règle 8).
create table if not exists public.subscriptions (
  id                     uuid primary key default gen_random_uuid(),
  care_recipient_id      uuid not null unique references public.care_recipients (id) on delete cascade,
  stripe_customer_id     text check (char_length(stripe_customer_id) between 1 and 255),
  stripe_subscription_id text unique check (char_length(stripe_subscription_id) between 1 and 255),
  status                 text check (status in (
    'incomplete', 'incomplete_expired', 'trialing', 'active',
    'past_due', 'canceled', 'unpaid', 'paused'
  )),
  trial_ends_at          timestamptz,
  current_period_end     timestamptz,
  updated_at             timestamptz not null default now() -- aucun trigger : le webhook l'écrit à chaque changement
);

alter table public.subscriptions enable row level security;

-- 2. Lecture seule par l'API. Aucun droit d'écriture, pour aucun rôle connecté :
--    seule la clé service (webhook Stripe, #258) écrit. Les identifiants Stripe ne
--    servent à aucun écran : on ne les expose pas, et une colonne ajoutée plus
--    tard reste fermée tant qu'on ne l'ajoute pas ici.
revoke all on public.subscriptions from anon, authenticated;
grant select (id, care_recipient_id, status, trial_ends_at, current_period_end, updated_at)
  on public.subscriptions to authenticated;

-- Le cercle accepté (is_in_circle, créateur compris) et le compte Aîné lié.
drop policy if exists "subscriptions_select" on public.subscriptions;
create policy "subscriptions_select"
  on public.subscriptions for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or care_recipient_id = public.my_care_recipient_id()
  );

-- 3. L'essai de 14 jours, posé à la création de la personne aidée, sans carte.
--    Security definer : le compte qui crée la fiche n'a aucun droit d'écriture
--    sur subscriptions. Non appelable à la main.
create or replace function public.start_subscription_trial()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.subscriptions (care_recipient_id, trial_ends_at)
    values (new.id, now() + interval '14 days')
    on conflict (care_recipient_id) do nothing;
  return new;
end;
$$;

revoke all on function public.start_subscription_trial() from public, anon, authenticated;

drop trigger if exists care_recipients_start_trial on public.care_recipients;
create trigger care_recipients_start_trial
  after insert on public.care_recipients
  for each row execute function public.start_subscription_trial();

-- Les personnes aidées déjà présentes reçoivent 14 jours à partir de la migration.
insert into public.subscriptions (care_recipient_id, trial_ends_at)
select cr.id, now() + interval '14 days'
from public.care_recipients cr
where not exists (
  select 1 from public.subscriptions s where s.care_recipient_id = cr.id
)
on conflict (care_recipient_id) do nothing;

-- 4. L'accès est ouvert pendant l'essai (trial_ends_at), ou quand l'abonnement
--    est `active` ou `trialing`. Tout autre cas, y compris sans ligne, le ferme.
--    `trialing` reste ouvert même après trial_ends_at : Stripe le fait passer en
--    `active` ou `past_due` à la fin de l'essai avec carte, et le webhook relaie.
--    Un essai encore en cours ouvre l'accès même si l'abonnement est `canceled`
--    (les 14 jours sont acquis). Pour garder `past_due`, ajouter sa valeur ici.
--    Security definer, comme is_in_circle : les politiques des autres tables
--    l'appelleront sans dépendre de la RLS de subscriptions. Elle ne rend qu'un
--    booléen, sans identifiant Stripe.
create or replace function public.has_active_access(p_care_recipient_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select s.trial_ends_at > now() or s.status in ('active', 'trialing')
      from public.subscriptions s
      where s.care_recipient_id = p_care_recipient_id
    ),
    false
  );
$$;

revoke all on function public.has_active_access(uuid) from public, anon;
grant execute on function public.has_active_access(uuid) to authenticated;
