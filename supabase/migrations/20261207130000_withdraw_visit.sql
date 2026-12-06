-- Le visiteur retire une visite que la personne aidée n'a pas encore acceptée (#36).
--
-- Pourquoi : une proposition envoyée ne se reprenait pas. L'activité de la visite
-- passe en annulée (`cancelled_at`), comme une activité de structure : la proposition
-- disparaît de l'app Aîné, qui ne lit que les activités non annulées. L'inscription
-- passe en refusee avec la trace (`cancelled_by`), pour qu'une réponse tardive ne
-- la rende pas acceptée. Aucune ligne n'est supprimée. Seul l'auteur de la visite la retire, et seulement tant que la
-- personne aidée n'a pas répondu : après, c'est elle qui annule (`cancel_visit`).
create or replace function public.withdraw_visit(p_activity_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  act       public.activities%rowtype;
  reg       public.registrations%rowtype;
begin
  if caller_id is null then
    raise exception 'Connecte-toi pour retirer une visite.' using errcode = '42501';
  end if;

  -- Le filtre sur l'auteur vient avant le verrou : la visite d'un autre et une
  -- visite qui n'existe pas rendent la même erreur.
  select * into act
    from public.activities
    where id = p_activity_id
      and type = 'visite'
      and created_by = caller_id
    for update;

  if not found
     or not (public.is_in_circle(act.care_recipient_id) or public.is_my_resident(act.care_recipient_id)) then
    raise exception 'Cette visite n''existe plus.' using errcode = 'P0002';
  end if;

  -- Déjà retirée : rien à refaire, la date d'origine reste.
  if act.cancelled_at is not null then
    return;
  end if;

  -- Le verrou d'abord : si la personne aidée répond en même temps, soit sa
  -- réponse passe avant et le retrait est refusé, soit le retrait passe avant et
  -- sa réponse ne trouve plus de proposition en attente.
  select * into reg from public.registrations where activity_id = act.id for update;
  if reg.status is distinct from 'proposee' then
    raise exception 'La personne a déjà répondu à cette visite.' using errcode = '22023';
  end if;

  if act.ends_at <= now() then
    raise exception 'Cette visite est déjà passée.' using errcode = '22023';
  end if;

  update public.activities set cancelled_at = now() where id = act.id;
  -- L'inscription passe en refusee avec la trace, comme une annulation : une
  -- réponse tardive « Oui » sur une visite retirée ne la rend jamais acceptée.
  update public.registrations
    set status = 'refusee', cancelled_by = caller_id, cancelled_at = now()
    where id = reg.id;
end;
$$;

revoke all on function public.withdraw_visit(uuid) from public, anon;
grant execute on function public.withdraw_visit(uuid) to authenticated;
