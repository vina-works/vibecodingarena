-- Une inscription naît toujours au statut `proposee`, sans tâche liée (#66).
--
-- FAM-14 : c'est une proposition que la personne aidée accepte ou refuse
-- ensuite. Avant, la politique d'insert laissait un membre du cercle (ou une
-- structure) créer une inscription déjà `acceptee` ou `refusee`, et la lier à
-- la tâche d'une autre personne aidée : contrairement à `registrations_update`,
-- elle ne contrôlait pas task_id.
--
-- Les conditions d'avant restent (auteur = le compte connecté, membre du
-- cercle, ou structure de l'activité pour un de ses résidents, règle de #38
-- aussi posée par la politique restrictive registrations_insert_linked_care_recipient). Le passage à `acceptee` et le lien avec
-- la tâche se font ensuite par un update, contrôlé par `registrations_update`.
-- Le trigger qui crée la tâche `accompagnement` (ticket #24) remplit task_id par
-- un update en security definer, pas par un insert : il n'est pas concerné.

drop policy if exists "registrations_insert" on public.registrations;
create policy "registrations_insert"
  on public.registrations for insert to authenticated
  with check (
    registered_by = (select auth.uid())
    and status = 'proposee'
    and task_id is null
    and (
      public.is_in_circle(care_recipient_id)
      or (
        public.is_staff_of_activity(activity_id)
        and public.is_my_resident(care_recipient_id)
      )
    )
  );
