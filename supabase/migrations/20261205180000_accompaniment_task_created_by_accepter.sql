-- La tâche `accompagnement` créée à l'acceptation d'une inscription a pour
-- créateur le membre du cercle qui accepte, et non plus l'auteur de la
-- proposition (décision de Terence, 5 décembre). Quand une structure propose
-- son activité, la tâche reste ainsi au nom de la famille qui l'a acceptée.
--
-- Seule la valeur de created_by change. Le garde de la fonction assure déjà
-- que auth.uid(), s'il est rempli, est un membre du cercle de la personne aidée.
-- Le trigger et les droits sur la fonction ne changent pas.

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

  -- Un repassage à `acceptee` ne crée pas de doublon : la tâche existe déjà
  -- (ou l'appelant en a lié une, contrôlée par la politique registrations_update).
  if tg_op = 'UPDATE' and old.status = 'acceptee' then
    return null;
  end if;
  if new.task_id is not null then
    return null;
  end if;

  -- La fonction contourne la RLS de tasks : elle ne crée une tâche que pour qui
  -- aurait pu la créer lui-même (un membre du cercle), ou pour un appel serveur
  -- sans compte (migration, seed, clé service). Pour un update, la politique
  -- registrations_update l'impose déjà ; ce garde couvre aussi l'insert, qu'une
  -- structure peut faire sur son activité.
  if (select auth.uid()) is not null
     and not public.is_in_circle(new.care_recipient_id) then
    return null;
  end if;

  select a.title, a.starts_at, a.location
    into activity_title, activity_starts, activity_location
    from public.activities a
    where a.id = new.activity_id;

  -- Le créateur est le membre du cercle qui accepte (décision de Terence,
  -- 5 décembre). Pour un appel serveur sans compte, auth.uid() est vide :
  -- on retombe sur l'auteur de la proposition, la colonne étant obligatoire.
  insert into public.tasks (care_recipient_id, title, type, due_at, note, created_by)
  values (
    new.care_recipient_id,
    'Accompagnement : ' || activity_title,
    'accompagnement',
    activity_starts,
    'Lieu : ' || activity_location,
    coalesce((select auth.uid()), new.registered_by)
  )
  returning id into new_task_id;

  -- Ne touche que task_id : le trigger, limité à `update of status`, ne se relance pas.
  update public.registrations
    set task_id = new_task_id
    where id = new.id;

  return null;
end;
$$;
