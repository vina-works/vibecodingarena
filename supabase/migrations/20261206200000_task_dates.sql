-- Fin et réalisation d'une tâche, pour compter le temps donné dans le
-- compteur d'équité et le filtrer par mois ou par an (maquette aidant-equite,
-- demandé par Antoine le 6 décembre 2026).
--
-- ends_at : la fin, saisie par un membre du cercle. La durée se lit de due_at
-- à ends_at. Facultative : une course n'a pas forcément de fin.
--
-- done_at : le moment où la tâche est passée en fait. Posée par la base seule
-- (trigger tasks_set_done_at), jamais écrite par l'API : la valeur envoyée à
-- l'insertion est ignorée, et la colonne n'est pas dans les droits d'update.

alter table public.tasks
  add column if not exists ends_at timestamptz,
  add column if not exists done_at timestamptz;

-- La table est petite et migrée hors trafic (voir .squawk.toml) : l'ajout
-- direct vérifie aussi les lignes d'avant, qui n'ont pas de fin.
alter table public.tasks
  -- squawk-ignore constraint-missing-not-valid
  add constraint tasks_ends_after_due
  check (ends_at is null or due_at is null or ends_at >= due_at);

-- Les tâches déjà faites n'ont pas de trace du moment : leur échéance, sinon
-- leur création, en tient lieu. Une échéance future est ramenée à maintenant :
-- une tâche faite ne l'a pas été demain.
update public.tasks
   set done_at = least(coalesce(due_at, created_at), now())
 where status = 'fait'
   and done_at is null;

create or replace function public.tasks_set_done_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'fait' then
    -- Une tâche déjà faite garde sa date, même si on retouche sa note.
    if tg_op = 'UPDATE' and old.status = 'fait' then
      new.done_at := old.done_at;
    else
      new.done_at := now();
    end if;
  else
    new.done_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists tasks_set_done_at on public.tasks;
create trigger tasks_set_done_at
  before insert or update on public.tasks
  for each row execute function public.tasks_set_done_at();

-- La fin se saisit comme l'échéance ; done_at reste hors des droits d'update.
grant update (ends_at) on public.tasks to authenticated;
