-- #13 (FAM-03) : révocation d'une invitation au cercle.
--
-- Séparée de 20261206090000_circle_invitations.sql pour garder chaque migration
-- courte. Mêmes personnes que pour la création : le créateur de la personne
-- aidée, ou un principal qui a accepté (can_manage_circle_invitations).

create or replace function public.revoke_circle_invitation(p_invitation_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  target public.circle_invitations%rowtype;
begin
  if (select auth.uid()) is null then
    raise exception 'only the principal caregiver can manage invitations' using errcode = '42501';
  end if;

  select * into target
    from public.circle_invitations ci
   where ci.id = p_invitation_id
     for update;

  if not found then
    raise exception 'invitation not found' using errcode = 'P0002';
  end if;

  if not public.can_manage_circle_invitations(target.care_recipient_id) then
    raise exception 'only the principal caregiver can manage invitations' using errcode = '42501';
  end if;

  if target.accepted_at is not null then
    raise exception 'invitation already accepted' using errcode = '55000';
  end if;

  -- Déjà révoquée : rien à faire, la date de révocation reste la première.
  update public.circle_invitations ci
     set revoked_at = now()
   where ci.id = p_invitation_id
     and ci.revoked_at is null;
end;
$$;

revoke all on function public.revoke_circle_invitation(uuid) from public, anon;
grant execute on function public.revoke_circle_invitation(uuid) to authenticated;
