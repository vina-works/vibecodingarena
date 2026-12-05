-- Quand une inscription passe à `acceptee`, la base crée la tâche `accompagnement`
-- du planning et la lie à l'inscription par `task_id` (FAM-14, ticket #24).
-- Le faire en base garantit la tâche quel que soit le front qui accepte
-- (app Famille, app web, écran de réponse de la personne aidée plus tard).
--
-- Trigger AFTER et non BEFORE : la politique registrations_update vérifie
-- task_id avec task_belongs_to_care_recipient, une fonction STABLE qui ne voit
-- pas une tâche insérée pendant la même requête. Remplir task_id dans un
-- trigger BEFORE ferait donc échouer l'update. Ici, la requête de l'appelant
-- passe la RLS avec task_id vide, puis la fonction lie la tâche par un second
-- update. Conséquence : le RETURNING de la requête d'origine montre encore
-- task_id vide ; il faut relire la ligne pour l'avoir.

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

  -- Le créateur est l'auteur de la proposition : la colonne est obligatoire et
  -- auth.uid() est vide pour un appel serveur.
  insert into public.tasks (care_recipient_id, title, type, due_at, note, created_by)
  values (
    new.care_recipient_id,
    'Accompagnement : ' || activity_title,
    'accompagnement',
    activity_starts,
    'Lieu : ' || activity_location,
    new.registered_by
  )
  returning id into new_task_id;

  -- Ne touche que task_id : le trigger, limité à `update of status`, ne se relance pas.
  update public.registrations
    set task_id = new_task_id
    where id = new.id;

  return null;
end;
$$;

-- Seul le trigger appelle cette fonction.
revoke all on function public.create_accompaniment_task() from public, anon, authenticated;

drop trigger if exists registrations_create_accompaniment_task on public.registrations;
create trigger registrations_create_accompaniment_task
  after insert or update of status on public.registrations
  for each row
  execute function public.create_accompaniment_task();
