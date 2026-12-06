-- Fil du cercle (#401) : les messages que les membres d'un cercle familial
-- s'écrivent autour de la personne aidée.
--
-- Règles :
--   1. Seuls les membres qui ont accepté (is_in_circle) lisent et écrivent.
--   2. Chacun écrit en son nom : author_id est l'appelant.
--   3. Un message ne se modifie pas et ne se supprime pas par l'API.
--   4. Comme les tâches, le fil demande un accès actif (abonnement).

create table if not exists public.circle_messages (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  author_id         uuid not null references public.profiles (id) on delete cascade,
  body              text not null check (
    char_length(btrim(body)) > 0 and char_length(body) <= 2000
  ),
  created_at        timestamptz not null default now()
);

create index if not exists circle_messages_fil_idx
  on public.circle_messages (care_recipient_id, created_at);

alter table public.circle_messages enable row level security;

revoke all on public.circle_messages from anon, authenticated;
grant select, insert on public.circle_messages to authenticated;

drop policy if exists "circle_messages_select" on public.circle_messages;
create policy "circle_messages_select"
  on public.circle_messages for select to authenticated
  using (public.is_in_circle(care_recipient_id));

drop policy if exists "circle_messages_insert" on public.circle_messages;
create policy "circle_messages_insert"
  on public.circle_messages for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and public.is_in_circle(care_recipient_id)
  );

drop policy if exists "circle_messages_require_active_access" on public.circle_messages;
create policy "circle_messages_require_active_access"
  on public.circle_messages as restrictive for all to authenticated
  using (public.has_active_access(care_recipient_id))
  with check (public.has_active_access(care_recipient_id));
