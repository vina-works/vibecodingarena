-- Messages du cercle : le fil de discussion du cercle d'une personne aidée
-- (onglet Cercle de l'app Famille, onglet Messages de l'app Aîné).
--
-- Pourquoi une table à part : Antoine a tranché que le fil a ses propres
-- messages, distincts du Journal EHPAD et des tâches. Version 1 : texte seul.
-- Les photos, la voix et les cartes (Carnet du mois prêt) viendront après.
--
-- Règles :
-- - un message est écrit par un membre du cercle (is_in_circle), toujours en
--   son nom : l'auteur prend auth.uid() par défaut et l'API ne peut pas le
--   choisir (aucun droit d'insertion sur author_id ni created_at) ;
-- - il est lu par tout le cercle et par le compte Aîné lié ;
-- - aucun message n'est signé par l'app : author_id est obligatoire ;
-- - personne ne modifie ni ne supprime un message par l'API ;
-- - sans accès actif (#260), plus de lecture ni d'écriture.

create table if not exists public.circle_messages (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  -- Un compte supprimé emporte ses messages : on ne garde pas d'écrit sans auteur.
  author_id         uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  -- Au moins un caractère hors blancs, avec les espaces Unicode que trim() de
  -- Dart retire (même jeu que care_recipient_interests_valid, #168).
  body              text not null
    constraint circle_messages_body_length_check
    check (
      char_length(body) <= 2000
      and btrim(body, U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000') <> ''
    ),
  created_at        timestamptz not null default now()
);

create index if not exists circle_messages_care_recipient_created_idx
  on public.circle_messages (care_recipient_id, created_at desc);
create index if not exists circle_messages_author_idx
  on public.circle_messages (author_id);

alter table public.circle_messages enable row level security;

revoke all on public.circle_messages from anon, authenticated;
grant select on public.circle_messages to authenticated;
grant insert (care_recipient_id, body) on public.circle_messages to authenticated;

drop policy if exists "circle_messages_select" on public.circle_messages;
create policy "circle_messages_select"
  on public.circle_messages for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or care_recipient_id = public.my_care_recipient_id()
  );

drop policy if exists "circle_messages_insert" on public.circle_messages;
create policy "circle_messages_insert"
  on public.circle_messages for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and public.is_in_circle(care_recipient_id)
  );

-- Même porte que les autres données de la personne aidée (#260).
drop policy if exists "circle_messages_require_active_access" on public.circle_messages;
create policy "circle_messages_require_active_access"
  on public.circle_messages as restrictive for all to authenticated
  using (public.has_active_access(care_recipient_id))
  with check (public.has_active_access(care_recipient_id));

-- Lecture du fil avec le nom et la photo de chaque auteur, du plus récent au
-- plus ancien. Security definer parce que le compte Aîné lié ne lit pas les
-- profils du cercle, et qu'un membre sorti du cercle doit garder son nom sur
-- ses anciens messages. La fonction refait donc la vérification de la RLS.
-- Elle ne lit dans profiles que display_name, full_name et photo_path
-- (AGENTS.md, règle 8).
create or replace function public.list_circle_messages(
  p_care_recipient_id uuid,
  p_limit integer default 200
)
returns table (
  id uuid,
  care_recipient_id uuid,
  author_id uuid,
  author_display_name text,
  author_full_name text,
  author_photo_path text,
  body text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, m.care_recipient_id, m.author_id,
         p.display_name, p.full_name, p.photo_path,
         m.body, m.created_at
  from public.circle_messages m
  join public.profiles p on p.id = m.author_id
  where m.care_recipient_id = p_care_recipient_id
    and (
      public.is_in_circle(p_care_recipient_id)
      or p_care_recipient_id = public.my_care_recipient_id()
    )
    and public.has_active_access(p_care_recipient_id)
  order by m.created_at desc, m.id desc
  limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

revoke all on function public.list_circle_messages(uuid, integer) from public, anon;
grant execute on function public.list_circle_messages(uuid, integer) to authenticated;
