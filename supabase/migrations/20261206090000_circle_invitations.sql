-- #13 (FAM-03) : invitations au cercle par lien.
--
-- L'aidant principal invite une adresse e-mail. Le lien porte un jeton aléatoire
-- que la base ne garde jamais en clair : seule son empreinte sha256 est stockée,
-- et elle n'est lisible par aucun compte. Tout passe par des fonctions : aucune
-- écriture directe. L'acceptation et l'aperçu du lien viennent dans une autre
-- migration.

create table if not exists public.circle_invitations (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  -- Comparée telle quelle pour révoquer une invitation en double : toujours en
  -- minuscules, sans espaces.
  email             text not null check (
                      char_length(email) <= 254
                      and email = lower(email)
                      and email !~ '[[:space:]]'
                    ),
  token_hash        bytea not null unique,
  invited_by        uuid not null references public.profiles (id) on delete cascade,
  created_at        timestamptz not null default now(),
  expires_at        timestamptz not null default now() + interval '7 days',
  accepted_at       timestamptz,
  accepted_by       uuid references public.profiles (id) on delete set null,
  revoked_at        timestamptz,
  -- Rempli par l'Edge Function d'envoi de l'e-mail.
  email_sent_at     timestamptz,
  constraint circle_invitations_not_accepted_and_revoked
    check (accepted_at is null or revoked_at is null)
);

create index if not exists circle_invitations_care_recipient_id_idx
  on public.circle_invitations (care_recipient_id);
-- Sert au plafond horaire par compte.
create index if not exists circle_invitations_invited_by_created_at_idx
  on public.circle_invitations (invited_by, created_at);
-- Une seule invitation en attente par adresse et par cercle, même si deux
-- créations se croisent.
create unique index if not exists circle_invitations_one_pending_per_email
  on public.circle_invitations (care_recipient_id, email)
  where accepted_at is null and revoked_at is null;

alter table public.circle_invitations enable row level security;

revoke all on public.circle_invitations from anon, authenticated;
-- Toutes les colonnes sauf token_hash : le jeton ne sort jamais de la base. Un
-- `select *` échoue donc en 42501 : la couche data liste ses colonnes.
grant select (id, care_recipient_id, email, invited_by, created_at, expires_at,
              accepted_at, accepted_by, revoked_at, email_sent_at)
  on public.circle_invitations to authenticated;

-- is_in_circle compte aussi les invités qui n'ont pas accepté (#158) : ici, seul
-- le cercle qui a accepté compte.
create or replace function public.is_joined_in_circle(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.circle_members
     where care_recipient_id = target_care_recipient
       and profile_id = (select auth.uid())
       and joined_at is not null
  )
  or exists (
    select 1 from public.care_recipients
     where id = target_care_recipient
       and created_by = (select auth.uid())
  );
$$;

revoke all on function public.is_joined_in_circle(uuid) from public, anon;
grant execute on function public.is_joined_in_circle(uuid) to authenticated;

drop policy if exists "circle_invitations_select" on public.circle_invitations;
create policy "circle_invitations_select"
  on public.circle_invitations for select to authenticated
  using (public.is_joined_in_circle(care_recipient_id));

-- Qui gère les invitations : le créateur de la personne aidée, ou un principal
-- qui a accepté. Même prédicat que circle_members_guard_role (20261205220000).
-- Interne : appelée seulement par les fonctions ci-dessous.
create or replace function public.can_manage_circle_invitations(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.care_recipients
     where id = target_care_recipient
       and created_by = (select auth.uid())
  )
  or exists (
    select 1 from public.circle_members
     where care_recipient_id = target_care_recipient
       and profile_id = (select auth.uid())
       and role = 'principal'
       and joined_at is not null
  );
$$;

revoke all on function public.can_manage_circle_invitations(uuid) from public, anon, authenticated;

create or replace function public.create_circle_invitation(p_care_recipient_id uuid, p_email text)
returns table (id uuid, token text, expires_at timestamptz)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  caller uuid := (select auth.uid());
  normalized text := lower(btrim(p_email));
begin
  if caller is null or not public.can_manage_circle_invitations(p_care_recipient_id) then
    raise exception 'only the principal caregiver can manage invitations' using errcode = '42501';
  end if;

  if normalized is null
     or char_length(normalized) > 254
     or normalized !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid email address' using errcode = '22023';
  end if;

  -- Sérialise les créations d'un même cercle et d'un même compte : sans ça, deux
  -- appels simultanés passeraient chacun sous le plafond.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_care_recipient_id::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(caller::text, 1));

  -- Inviter de nouveau la même adresse remplace le lien précédent. Si un plafond
  -- refuse ensuite la création, l'exception annule aussi cette révocation.
  update public.circle_invitations ci
     set revoked_at = now()
   where ci.care_recipient_id = p_care_recipient_id
     and ci.email = normalized
     and ci.accepted_at is null
     and ci.revoked_at is null;

  if (select count(*) from public.circle_invitations ci
       where ci.care_recipient_id = p_care_recipient_id
         and ci.accepted_at is null
         and ci.revoked_at is null
         and ci.expires_at > now()) >= 20 then
    raise exception 'too many pending invitations in this circle' using errcode = '54000';
  end if;

  -- Les invitations révoquées comptent : révoquer puis réinviter ne contourne pas
  -- le plafond.
  if (select count(*) from public.circle_invitations ci
       where ci.invited_by = caller
         and ci.created_at > now() - interval '1 hour') >= 10 then
    raise exception 'too many invitations this hour' using errcode = '54000';
  end if;

  -- 32 octets aléatoires en base64url sans remplissage : 43 caractères.
  token := pg_catalog.translate(
    pg_catalog.rtrim(pg_catalog.encode(extensions.gen_random_bytes(32), 'base64'), '='),
    '+/', '-_');

  insert into public.circle_invitations as ci (care_recipient_id, email, token_hash, invited_by)
  values (p_care_recipient_id, normalized, pg_catalog.sha256(pg_catalog.convert_to(token, 'UTF8')), caller)
  returning ci.id, ci.expires_at into id, expires_at;

  return next;
end;
$$;

revoke all on function public.create_circle_invitation(uuid, text) from public, anon;
grant execute on function public.create_circle_invitation(uuid, text) to authenticated;
