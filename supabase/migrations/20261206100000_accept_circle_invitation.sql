-- #13 (FAM-03) : rejoindre le cercle par un lien d'invitation. L'aperçu du lien
-- suit dans 20261206103000_circle_invitation_preview.sql.
--
-- Le lien porte le jeton en clair ; la base retrouve l'invitation par son
-- empreinte sha256. Le jeton se consomme une seule fois, par le premier compte
-- qui rejoint le cercle avec lui. Un membre qui rouvre un lien ne le consomme
-- pas : il reste valable pour la personne invitée.

-- Statut d'une invitation pour le compte connecté. L'aperçu et l'acceptation
-- suivent le même ordre, pour ne jamais se contredire. Interne.
create or replace function public.circle_invitation_status(p_invitation public.circle_invitations)
returns text
language sql
stable
set search_path = ''
as $$
  select case
    when (p_invitation).id is null then 'unknown'
    when (p_invitation).revoked_at is not null then 'revoked'
    -- Un compte qui a quitté le cercle ne revient pas avec un lien consommé.
    when (p_invitation).accepted_at is not null then
      case when (p_invitation).accepted_by = (select auth.uid())
                and public.is_joined_in_circle((p_invitation).care_recipient_id)
           then 'already_member' else 'used' end
    when (p_invitation).expires_at <= now() then 'expired'
    -- is_joined_in_circle : une ligne en attente de circle_members ne compte pas.
    when public.is_joined_in_circle((p_invitation).care_recipient_id) then 'already_member'
    else 'valid'
  end;
$$;

revoke all on function public.circle_invitation_status(public.circle_invitations)
  from public, anon, authenticated;

create or replace function public.accept_circle_invitation(p_token text)
returns table (status text, care_recipient_id uuid)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  caller uuid := (select auth.uid());
  target public.circle_invitations%rowtype;
begin
  if caller is null then
    raise exception 'sign in to join a circle' using errcode = '42501';
  end if;

  -- Verrouille l'invitation : deux comptes qui acceptent en même temps passent
  -- l'un après l'autre, et le second voit le jeton consommé.
  select * into target
    from public.circle_invitations ci
   where ci.token_hash = pg_catalog.sha256(pg_catalog.convert_to(coalesce(p_token, ''), 'UTF8'))
     for update;

  status := public.circle_invitation_status(target);

  if status = 'valid' then
    -- L'ancienne ligne en attente peut porter `principal` : on la remplace
    -- plutôt que de la mettre à jour, pour que l'invité entre toujours en
    -- `membre`, et sans passer par le garde de rôle d'une mise à jour.
    delete from public.circle_members cm
     where cm.care_recipient_id = target.care_recipient_id
       and cm.profile_id = caller
       and cm.joined_at is null;

    -- Un conflit ne vient que d'une acceptation simultanée du même compte par
    -- une autre invitation : il est alors déjà membre, et ce jeton reste intact.
    insert into public.circle_members as cm (care_recipient_id, profile_id, role, joined_at)
    values (target.care_recipient_id, caller, 'membre', now())
    on conflict do nothing;

    if found then
      update public.circle_invitations ci
         set accepted_at = now(), accepted_by = caller
       where ci.id = target.id;
      status := 'joined';
    else
      status := 'already_member';
    end if;
  end if;

  -- Le cercle n'est nommé qu'à qui en fait partie.
  if status in ('joined', 'already_member') then
    care_recipient_id := target.care_recipient_id;
  end if;
  return next;
end;
$$;

revoke all on function public.accept_circle_invitation(text) from public, anon;
grant execute on function public.accept_circle_invitation(text) to authenticated;
