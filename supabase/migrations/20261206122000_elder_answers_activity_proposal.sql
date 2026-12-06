-- La personne aidée répond à une proposition d'activité depuis l'app Aîné
-- (AIN-04, #34).
--
-- Pourquoi : la famille propose une activité en créant une inscription
-- `proposee` (FAM-14). Le compte Aîné lié (#95) ne lisait ni ne modifiait les
-- inscriptions de sa fiche : seule la famille pouvait répondre. Il lit
-- maintenant les inscriptions de sa seule fiche et répond une fois à une
-- proposition encore en attente. Rien d'autre ne bouge : il ne voit pas les
-- tâches de son cercle, ne crée ni ne supprime une inscription, et ne réécrit
-- pas une réponse déjà donnée.

-- 1. Lecture de ses propres inscriptions. La politique s'ajoute à
--    registrations_select (cercle, structure) : elle n'ouvre que la fiche liée
--    au compte connecté.
drop policy if exists "registrations_select_own_account" on public.registrations;
create policy "registrations_select_own_account"
  on public.registrations for select to authenticated
  using (care_recipient_id = public.my_care_recipient_id());

-- 2. Réponse à une proposition en attente, et à elle seule. Le USING limite
--    l'update aux lignes `proposee` de sa fiche : une réponse déjà donnée ne se
--    réécrit pas, l'update ne touche aucune ligne et ne rend pas d'erreur. Le
--    WITH CHECK fixe le statut final et laisse task_id vide : la tâche
--    d'accompagnement est créée par le trigger, jamais par l'app Aîné.
drop policy if exists "registrations_update_own_account" on public.registrations;
create policy "registrations_update_own_account"
  on public.registrations for update to authenticated
  using (
    care_recipient_id = public.my_care_recipient_id()
    and status = 'proposee'
  )
  with check (
    care_recipient_id = public.my_care_recipient_id()
    and status in ('acceptee', 'refusee')
    and task_id is null
  );

-- 3. La tâche d'accompagnement d'une réponse acceptée. Le trigger ne la créait
--    que pour un membre du cercle ; la personne aidée qui accepte doit aussi
--    l'obtenir, sinon sa famille voit une inscription acceptée sans
--    accompagnement à préparer. Même corps que la version en vigueur, deux cas
--    de plus : le compte lié, pour sa propre fiche uniquement, et la tâche
--    laissée au nom du membre qui a proposé, puisque le compte lié n'est pas
--    dans le cercle.
create or replace function public.create_accompaniment_task()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  activity_title    text;
  activity_starts   timestamptz;
  activity_location text;
  new_task_id       uuid;
begin
  if new.status <> 'acceptee' then
    return null;
  end if;

  if tg_op = 'UPDATE' and old.status = 'acceptee' then
    return null;
  end if;
  if new.task_id is not null then
    return null;
  end if;

  if (select auth.uid()) is not null
     and not public.is_in_circle(new.care_recipient_id)
     and public.my_care_recipient_id() is distinct from new.care_recipient_id then
    return null;
  end if;

  select a.title, a.starts_at, a.location
    into activity_title, activity_starts, activity_location
    from public.activities a
    where a.id = new.activity_id;

  -- Le créateur est le membre du cercle qui accepte (décision de Terence,
  -- 5 décembre). Le compte Aîné lié n'est pas dans le cercle : la tâche reste
  -- alors au nom du membre qui a proposé l'activité, comme pour un appel
  -- serveur sans compte, pour que la famille garde l'accompagnement.
  insert into public.tasks (care_recipient_id, title, type, due_at, note, created_by)
  values (
    new.care_recipient_id,
    'Accompagnement : ' || activity_title,
    'accompagnement',
    activity_starts,
    'Lieu : ' || activity_location,
    case
      when public.is_in_circle(new.care_recipient_id) then (select auth.uid())
      else new.registered_by
    end
  )
  returning id into new_task_id;

  update public.registrations
    set task_id = new_task_id
    where id = new.id;

  return null;
end;
$$;

revoke all on function public.create_accompaniment_task() from public, anon, authenticated;
