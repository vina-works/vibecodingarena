-- #13 (FAM-03) : aperçu d'un lien d'invitation, avant de rejoindre le cercle.
--
-- Séparé de 20261206100000_accept_circle_invitation.sql pour garder chaque
-- migration courte. Même statut que l'acceptation (circle_invitation_status),
-- sans rien consommer ni verrouiller.

create or replace function public.circle_invitation_preview(p_token text)
returns table (status text, care_recipient_name text, inviter_name text, expires_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  target public.circle_invitations%rowtype;
begin
  if (select auth.uid()) is null then
    raise exception 'sign in to open an invitation' using errcode = '42501';
  end if;

  select * into target
    from public.circle_invitations ci
   where ci.token_hash = pg_catalog.sha256(pg_catalog.convert_to(coalesce(p_token, ''), 'UTF8'));

  status := public.circle_invitation_status(target);
  -- Aucun nom tant que le lien ne mène pas au cercle.
  if status in ('valid', 'already_member') then
    select cr.full_name into care_recipient_name
      from public.care_recipients cr where cr.id = target.care_recipient_id;
    select p.display_name into inviter_name
      from public.profiles p where p.id = target.invited_by;
  end if;
  if status <> 'unknown' then
    expires_at := target.expires_at;
  end if;
  return next;
end;
$$;

revoke all on function public.circle_invitation_preview(text) from public, anon;
grant execute on function public.circle_invitation_preview(text) to authenticated;
