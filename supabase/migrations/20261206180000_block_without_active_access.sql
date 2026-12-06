-- #260 : sans accès actif (essai fini, abonnement annulé ou impayé), le cercle et
-- le compte Aîné ne lisent ni n'écrivent plus les données d'une personne aidée.
-- Les données restent en base : rien n'est supprimé ni archivé, et l'accès revient
-- dès que has_active_access() redevient vrai (#256).
--
-- Une politique RESTRICTIVE par table. Elle s'ajoute en ET aux politiques
-- permissives existantes (qui s'additionnent en OU) : elle ne peut que resserrer,
-- sans réécrire les politiques du cercle, du compte Aîné ni des structures. Une
-- politique permissive ajoutée plus tard reste donc bloquée elle aussi.
--
-- Le prédicat garde une porte pour les structures, dont l'accès ne passe pas par
-- l'abonnement d'une famille : le cas d'un résident d'EHPAD sur devis attend la
-- réponse de Terence sur #256. En attendant, leur comportement ne change pas.
--
-- Cette porte ne vaut que pour un compte hors du cercle et autre que le compte
-- Aîné lié. Sans cela, un membre bloqué se rouvrirait l'accès sans payer : il
-- crée une structure (create_organization), rattache la fiche à son EHPAD
-- (care_recipients.ehpad_id, modifiable par le cercle) ou y propose une activité,
-- puis passe pour du personnel. Un compte du cercle ne compte donc jamais comme
-- structure ici, quitte à perdre sa vue de personnel tant que l'accès est fermé.
-- Le même contournement avec un second compte (celui-ci crée la structure, le
-- membre bloqué y rattache la fiche) est fermé en refusant de changer
-- `ehpad_id` sans accès actif (§ 6). Reste ouvert : un rattachement posé pendant
-- l'essai ou l'abonnement garde son effet après coup. C'est le pendant du résident
-- d'EHPAD sur devis : décision de Terence sur #256.
--
-- Restent lisibles sans accès actif : care_recipients, circle_members et
-- subscriptions, pour que l'aidant principal voie l'état et puisse payer.

-- 1. Tâches : aucune structure n'y touche, l'accès actif suffit.
drop policy if exists "tasks_require_active_access" on public.tasks;
create policy "tasks_require_active_access"
  on public.tasks as restrictive for all to authenticated
  using (public.has_active_access(care_recipient_id))
  with check (public.has_active_access(care_recipient_id));

-- 2. Inscriptions : la structure de l'activité et l'EHPAD du résident gardent leurs
--    lectures et leurs écritures (is_my_resident couvre l'inscription d'un résident
--    à un atelier par le personnel de son EHPAD).
drop policy if exists "registrations_require_active_access" on public.registrations;
create policy "registrations_require_active_access"
  on public.registrations as restrictive for all to authenticated
  using (
    public.has_active_access(care_recipient_id)
    or (
      (public.is_staff_of_activity(activity_id) or public.is_my_resident(care_recipient_id))
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from public.my_care_recipient_id()
    )
  )
  with check (
    public.has_active_access(care_recipient_id)
    or (
      (public.is_staff_of_activity(activity_id) or public.is_my_resident(care_recipient_id))
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from public.my_care_recipient_id()
    )
  );

-- 3. Nouvelles du journal : l'EHPAD qui les écrit garde ses droits.
drop policy if exists "journal_entries_require_active_access" on public.journal_entries;
create policy "journal_entries_require_active_access"
  on public.journal_entries as restrictive for all to authenticated
  using (
    public.has_active_access(care_recipient_id)
    or (
      ehpad_id = public.my_organization_id()
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from public.my_care_recipient_id()
    )
  )
  with check (
    public.has_active_access(care_recipient_id)
    or (
      ehpad_id = public.my_organization_id()
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from public.my_care_recipient_id()
    )
  );

-- 4. Carnets du mois : lecture seule par l'API (la fonction de
--    génération écrit avec la clé service, que la RLS ne touche pas).
drop policy if exists "monthly_recaps_require_active_access" on public.monthly_recaps;
create policy "monthly_recaps_require_active_access"
  on public.monthly_recaps as restrictive for select to authenticated
  using (
    public.has_active_access(care_recipient_id)
    or (
      public.is_my_resident(care_recipient_id)
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from public.my_care_recipient_id()
    )
  );

-- 5. PDF des Carnets du mois. Une politique restrictive sur storage.objects
--    toucherait tous les buckets : on réécrit la politique du seul bucket
--    monthly-recaps, en ne gardant que ce qu'elle accordait déjà (20261206130000),
--    avec l'accès actif exigé pour le cercle et le compte Aîné, et la même
--    réserve que ci-dessus pour la porte des structures.
drop policy if exists "monthly_recaps_objects_select" on storage.objects;
create policy "monthly_recaps_objects_select"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'monthly-recaps'
    and exists (
      select 1
      from public.care_recipients cr
      where cr.id::text = (storage.foldername(name))[1]
        and (
          (public.is_in_circle(cr.id) or cr.id = public.my_care_recipient_id())
          and public.has_active_access(cr.id)
          or (
            public.is_my_resident(cr.id)
            and not public.is_in_circle(cr.id)
            and cr.id is distinct from public.my_care_recipient_id()
          )
        )
    )
  );

-- 6. Le rattachement à un EHPAD ne se change plus sans accès actif. Sans cela, un
--    membre bloqué rattache la fiche à la structure d'un second compte, qui passe
--    la porte des structures. Un déclencheur plutôt qu'une politique : une
--    politique restrictive sur care_recipients fermerait aussi les autres champs
--    de la fiche, que le ticket laisse ouverts. Les appels sans compte (clé
--    service, migrations) ne sont pas concernés.
create or replace function public.care_recipients_guard_ehpad_without_access()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.uid()) is not null
     and new.ehpad_id is distinct from old.ehpad_id
     and not public.has_active_access(new.id) then
    raise exception 'ehpad_id cannot change without active access' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.care_recipients_guard_ehpad_without_access() from public, anon, authenticated;

drop trigger if exists care_recipients_guard_ehpad on public.care_recipients;
create trigger care_recipients_guard_ehpad
  before update of ehpad_id on public.care_recipients
  for each row execute function public.care_recipients_guard_ehpad_without_access();
