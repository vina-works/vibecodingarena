-- Durcissement des invitations au cercle (suites de l'audit de 20261206090000) :
-- 1. Plafonds par adresse invitée sur 24 heures : 2 au plus par couple
--    (care_recipient_id, email) et 5 au plus tous cercles confondus, vérifiés
--    avant toute révocation de l'invitation précédente.
-- 2. Lecture de circle_invitations restreinte à l'aidant principal (créateur de
--    la personne aidée ou principal ayant accepté) et au destinataire pour sa
--    propre ligne acceptée (`accepted_by = auth.uid()`).

-- Servent aux comptages sur 24 heures par adresse invitée.
-- squawk-ignore require-concurrent-index-creation
create index if not exists circle_invitations_recipient_email_created_at_idx
  on public.circle_invitations (care_recipient_id, email, created_at);

-- squawk-ignore require-concurrent-index-creation
create index if not exists circle_invitations_email_created_at_idx
  on public.circle_invitations (email, created_at);

-- Seul l'aidant principal lit les invitations du cercle (un simple membre ne
-- voit plus les adresses ni l'historique des invitations refusées ou révoquées) ;
-- un destinataire qui a accepté garde la lecture de sa propre ligne.
-- Utilise `is_circle_principal` (même prédicat que `can_manage_circle_invitations`,
-- mais exécutable par `authenticated` pour les politiques RLS ;
-- `can_manage_circle_invitations` reste interne).
drop policy if exists "circle_invitations_select" on public.circle_invitations;
create policy "circle_invitations_select"
  on public.circle_invitations for select to authenticated
  using (
    public.is_circle_principal(care_recipient_id)
    or accepted_by = (select auth.uid())
  );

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

  -- Sérialise les créations d'un même cercle, d'un même compte et d'une même
  -- adresse : sans ça, deux appels simultanés passeraient chacun sous les plafonds.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_care_recipient_id::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(caller::text, 1));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(normalized, 2));

  -- Plafonds par adresse vérifiés avant toute révocation : si un plafond refuse
  -- l'envoi, l'éventuelle invitation en attente reste intacte.
  if (select count(*) from public.circle_invitations ci
       where ci.care_recipient_id = p_care_recipient_id
         and ci.email = normalized
         and ci.created_at > now() - interval '24 hours') >= 2 then
    raise exception 'too many invitations for this email today' using errcode = '54000';
  end if;

  if (select count(*) from public.circle_invitations ci
       where ci.email = normalized
         and ci.created_at > now() - interval '24 hours') >= 5 then
    raise exception 'too many invitations for this email today' using errcode = '54000';
  end if;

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
