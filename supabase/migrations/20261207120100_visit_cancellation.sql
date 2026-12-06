-- La personne aidée annule une visite qu'elle avait acceptée (#36, AIN-06).
--
-- Pourquoi : une visite acceptée ne se défaisait pas (voir 20261206210000). La
-- personne aidée doit pouvoir changer d'avis depuis l'app Aîné, et la base garde
-- qui a annulé et quand. L'annulation ne supprime aucune ligne : l'inscription
-- passe en `refusee`, comme un refus, avec la trace. La notification de l'auteur
-- de la visite est une PR à part (elle attend #21 et #22).

-- 1. La trace. Aucune des deux colonnes n'est accordée en écriture aux comptes
--    connectés (le GRANT UPDATE de registrations ne couvre que status et task_id) :
--    seule la fonction ci-dessous les remplit.
alter table public.registrations
  add column if not exists cancelled_by uuid references public.profiles (id) on delete set null,
  add column if not exists cancelled_at timestamptz;

-- Une trace n'existe que sur une inscription refusee, et un auteur d'annulation
-- ne va pas sans date. L'inverse reste permis : si le compte de l'auteur est
-- supprimé, cancelled_by passe à null et la date reste.
alter table public.registrations
  -- squawk-ignore constraint-missing-not-valid
  add constraint registrations_cancellation_shape check (
    (cancelled_at is not null or cancelled_by is null)
    and (cancelled_at is null or status = 'refusee')
  );

-- 2. Annuler une visite acceptée. La fonction contourne la RLS : elle vérifie
--    elle-même que l'appelant est le compte Aîné lié à la fiche. Une visite
--    d'une autre personne et une visite qui n'existe pas rendent la même
--    erreur, pour ne rien révéler. Les messages sont lus par un aîné : vouvoiement.
create or replace function public.cancel_visit(p_registration_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  reg       public.registrations%rowtype;
  act       public.activities%rowtype;
begin
  if caller_id is null then
    raise exception 'Connectez-vous pour annuler une visite.' using errcode = '42501';
  end if;

  -- Le filtre sur la fiche vient avant le verrou : un compte qui vise l'inscription
  -- d'un autre ne la verrouille pas et n'apprend rien de son existence.
  select * into reg
    from public.registrations
    where id = p_registration_id
      and care_recipient_id = (select public.my_care_recipient_id())
    for update;

  if not found then
    raise exception 'Cette visite n''existe plus.' using errcode = 'P0002';
  end if;

  -- Sans accès actif (essai fini, abonnement annulé, #260), la personne aidée
  -- n'écrit plus rien. La fonction contourne la RLS : elle vérifie l'accès
  -- elle-même, comme propose_visit et mark_registration_attendance.
  if not public.has_active_access(reg.care_recipient_id) then
    raise exception 'Votre accès est suspendu.' using errcode = '42501';
  end if;

  select * into act from public.activities where id = reg.activity_id;

  if act.type is distinct from 'visite' then
    raise exception 'Seule une visite peut être annulée ici.' using errcode = '22023';
  end if;

  -- Déjà annulée : rien à refaire, la trace d'origine reste.
  if reg.cancelled_at is not null then
    return;
  end if;

  if reg.status <> 'acceptee' then
    raise exception 'Cette visite n''a pas été acceptée.' using errcode = '22023';
  end if;

  if act.cancelled_at is not null then
    raise exception 'Cette visite n''existe plus.' using errcode = 'P0002';
  end if;
  if act.ends_at <= now() then
    raise exception 'Cette visite est déjà passée.' using errcode = '22023';
  end if;

  update public.registrations
    set status = 'refusee',
        cancelled_by = caller_id,
        cancelled_at = now()
    where id = reg.id;
end;
$$;

revoke all on function public.cancel_visit(uuid) from public, anon;
grant execute on function public.cancel_visit(uuid) to authenticated;
