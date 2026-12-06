-- #224 (PDF-01) : schéma SQL, bucket privé et RLS du Carnet du mois.
--
-- Pourquoi : chaque mois, l'Edge Function generate-monthly-recap produit un
-- PDF souvenir par personne aidée, l'enregistre dans le bucket privé
-- monthly-recaps et indexe sa ligne dans public.monthly_recaps. Aucun compte
-- connecté n'écrit ni dans la table ni dans le bucket : seule la clé service
-- de l'Edge Function y écrit. La lecture est réservée au cercle familial
-- accepté (is_in_circle), au compte Aîné lié (my_care_recipient_id()) et au
-- personnel de l'EHPAD qui héberge la personne aidée (is_my_resident).

-- 1. Table d'indexation des Carnets du mois.
create table if not exists public.monthly_recaps (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  period_month      text not null check (period_month ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
  storage_path      text not null check (char_length(btrim(storage_path)) between 1 and 500),
  title             text not null check (char_length(btrim(title)) between 1 and 200),
  summary_stats     jsonb not null default '{}'::jsonb check (jsonb_typeof(summary_stats) = 'object'),
  generated_at      timestamptz not null default now(),
  unique (care_recipient_id, period_month)
);

alter table public.monthly_recaps enable row level security;

revoke all on public.monthly_recaps from anon, authenticated;
grant select on public.monthly_recaps to authenticated;

drop policy if exists "monthly_recaps_select" on public.monthly_recaps;
create policy "monthly_recaps_select"
  on public.monthly_recaps for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or care_recipient_id = public.my_care_recipient_id()
    or public.is_my_resident(care_recipient_id)
  );

-- 2. Bucket privé Supabase Storage (PDF uniquement, taille bornée à 10 Mio).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'monthly-recaps',
  'monthly-recaps',
  false,
  10485760,
  array['application/pdf']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "monthly_recaps_objects_select" on storage.objects;
create policy "monthly_recaps_objects_select"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'monthly-recaps'
    and exists (
      select 1
      from public.care_recipients cr
      where cr.id::text = (storage.foldername(name))[1]
        and (
          public.is_in_circle(cr.id)
          or cr.id = public.my_care_recipient_id()
          or public.is_my_resident(cr.id)
        )
    )
  );

-- 3. Planification mensuelle pg_cron (le 1er de chaque mois à 06h00 UTC).
-- Les secrets d'environnement vivent dans Supabase Vault (jamais dans les
-- migrations) :
--   - monthly_recap_function_url : URL de l'Edge Function
--     (ex. https://vca.tenkko.fr/functions/v1/generate-monthly-recap sur tenkko,
--     ou http://host.docker.internal:54421/functions/v1/generate-monthly-recap en local)
--   - monthly_recap_cron_secret : jeton service_role ou secret cron vérifié par
--     l'Edge Function.
-- Si les secrets ne sont pas encore posés dans Vault (pile locale vierge ou CI),
-- la fonction sort proprement avec un simple avis.
create extension if not exists pg_cron;
create extension if not exists pg_net;

create or replace function public.trigger_monthly_recap_batch()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url    text;
  v_secret text;
begin
  select decrypted_secret into v_url
    from vault.decrypted_secrets
   where name = 'monthly_recap_function_url'
   limit 1;

  select decrypted_secret into v_secret
    from vault.decrypted_secrets
   where name = 'monthly_recap_cron_secret'
   limit 1;

  if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
    raise notice 'monthly_recap: secrets Vault absents, declenchement ignore';
    return;
  end if;

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_secret
    ),
    body := jsonb_build_object('mode', 'batch')
  );
end;
$$;

revoke all on function public.trigger_monthly_recap_batch() from public, anon, authenticated;

select cron.schedule(
  'generate-monthly-recaps',
  '0 6 1 * *',
  $$select public.trigger_monthly_recap_batch();$$
);
