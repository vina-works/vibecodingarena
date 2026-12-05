-- #13 : inviter un proche dans le cercle par e-mail, même s'il n'a pas encore
-- de compte.
--
-- circle_members exige un profil : on ne peut pas y ranger une adresse seule.
-- Une invitation garde donc l'adresse, un jeton à usage unique et une
-- expiration. Le lien envoyé par e-mail porte le jeton ; l'invité, connecté
-- avec cette même adresse, l'échange contre sa place dans le cercle.
--
-- Choix (écrits dans la PR, à valider par Terence) :
-- - inviter : tout membre qui a accepté, ou le créateur de la personne aidée ;
--   un invité qui n'a pas encore accepté n'invite pas ;
-- - rôle invité : toujours `membre` (seul l'aidant principal nomme un principal,
--   voir circle_members_guard_role) ;
-- - expiration : 7 jours ; renvoyer une invitation remplace la précédente ;
-- - seul le hash du jeton est stocké : une fuite de la table ne donne aucun lien.

create table if not exists public.circle_invitations (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  email             text not null check (char_length(email) between 3 and 254 and email = lower(email)),
  role              text not null default 'membre' check (role = 'membre'),
  token_hash        bytea not null unique,
  invited_by        uuid references public.profiles (id) on delete set null,
  created_at        timestamptz not null default now(),
  expires_at        timestamptz not null default now() + interval '7 days',
  accepted_at       timestamptz,
  accepted_by       uuid references public.profiles (id) on delete set null,
  revoked_at        timestamptz
);

create index if not exists circle_invitations_care_recipient_idx
  on public.circle_invitations (care_recipient_id);

alter table public.circle_invitations enable row level security;

-- Membre qui a accepté, ou créateur de la personne aidée. is_in_circle compte
-- aussi les invités en attente : ils ne doivent ni inviter ni lire les adresses.
create or replace function public.has_joined_circle(target_care_recipient uuid)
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

revoke all on function public.has_joined_circle(uuid) from public, anon;
grant execute on function public.has_joined_circle(uuid) to authenticated;

-- Lecture sans le hash ; aucune écriture directe : tout passe par les fonctions.
revoke all on public.circle_invitations from anon, authenticated;
grant select (id, care_recipient_id, email, role, invited_by, created_at, expires_at,
              accepted_at, accepted_by, revoked_at)
  on public.circle_invitations to authenticated;

drop policy if exists "circle_invitations_select" on public.circle_invitations;
create policy "circle_invitations_select"
  on public.circle_invitations for select to authenticated
  using (public.has_joined_circle(care_recipient_id));

-- Crée l'invitation et rend le jeton en clair, une seule fois : il part dans
-- l'e-mail et n'est plus jamais lisible ensuite.
create or replace function public.create_circle_invitation(
  target_care_recipient uuid,
  invitee_email text
)
returns table (invitation_id uuid, token text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
  address text := lower(btrim(coalesce(invitee_email, '')));
  raw_token text;
  new_id uuid;
begin
  if caller is null or not public.has_joined_circle(target_care_recipient) then
    raise exception 'only a circle member can invite' using errcode = '42501';
  end if;

  if char_length(address) > 254 or address !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'invalid email' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.circle_members m
      join public.profiles p on p.id = m.profile_id
     where m.care_recipient_id = target_care_recipient
       and m.joined_at is not null
       and lower(p.email) = address
  ) or exists (
    select 1 from public.care_recipients c
      join public.profiles p on p.id = c.created_by
     where c.id = target_care_recipient
       and lower(p.email) = address
  ) then
    raise exception 'already a circle member' using errcode = '23505';
  end if;

  -- Un seul lien vaut à la fois pour une adresse et une personne aidée.
  update public.circle_invitations
     set revoked_at = now()
   where care_recipient_id = target_care_recipient
     and email = address
     and accepted_at is null
     and revoked_at is null;

  raw_token := encode(extensions.gen_random_bytes(32), 'hex');

  insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by)
  values (target_care_recipient, address, extensions.digest(raw_token, 'sha256'), caller)
  returning id into new_id;

  return query select new_id, raw_token;
end;
$$;

revoke all on function public.create_circle_invitation(uuid, text) from public, anon;
grant execute on function public.create_circle_invitation(uuid, text) to authenticated;

-- Échange le jeton contre une place acceptée dans le cercle. L'adresse du
-- compte connecté doit être celle de l'invitation : un lien transféré à un
-- autre compte ne le fait pas entrer.
create or replace function public.accept_circle_invitation(invitation_token text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
  caller_email text;
  invitation public.circle_invitations%rowtype;
begin
  if caller is null then
    raise exception 'sign in to accept an invitation' using errcode = '42501';
  end if;

  select * into invitation
    from public.circle_invitations
   where token_hash = extensions.digest(coalesce(invitation_token, ''), 'sha256')
     and accepted_at is null
     and revoked_at is null
   for update;

  if not found then
    raise exception 'invitation not found' using errcode = 'P0002';
  end if;

  if invitation.expires_at <= now() then
    raise exception 'invitation expired' using errcode = 'P0001';
  end if;

  select lower(email) into caller_email from auth.users where id = caller;
  if caller_email is distinct from invitation.email then
    raise exception 'invitation for another email' using errcode = '42501';
  end if;

  -- Une ligne en attente peut déjà exister : on la passe acceptée, sans
  -- toucher au rôle (circle_members_guard_role le refuserait).
  insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
  values (invitation.care_recipient_id, caller, invitation.role, now())
  on conflict (care_recipient_id, profile_id)
  do update set joined_at = coalesce(public.circle_members.joined_at, now());

  update public.circle_invitations
     set accepted_at = now(), accepted_by = caller
   where id = invitation.id;

  return invitation.care_recipient_id;
end;
$$;

revoke all on function public.accept_circle_invitation(text) from public, anon;
grant execute on function public.accept_circle_invitation(text) to authenticated;
