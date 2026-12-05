-- #27 (FAM-17, partie 1) : le payeur d'une dépense.
--
-- tasks.paid_by désigne le profil qui a payé une dépense. Il se remplit quand
-- la dépense est marquée faite. Le compteur d'équité (partie 2) le lira.
--
-- Le payeur est forcément du cercle de la personne aidée : un membre qui a
-- accepté (joined_at rempli) ou le créateur de la personne aidée, comme dans
-- shares_circle_with. Un invité qui n'a pas accepté n'en fait pas partie : son
-- pseudo n'est pas lisible par le cercle, l'écran ne saurait pas le nommer.
--
-- La vérification est un trigger : une contrainte check ne lit pas d'autre
-- table. Elle vaut pour tout le monde, appels serveur compris (seed, Edge
-- Function) : c'est la validité de la donnée qu'elle protège, pas l'appelant.

alter table public.tasks
  add column if not exists paid_by uuid references public.profiles (id) on delete set null;

-- Les droits de colonne s'ajoutent à ceux de 20261205150000 : un membre du
-- cercle (politique tasks_update) peut poser le payeur. L'insert est accordé
-- sur toute la table : le trigger couvre donc aussi l'insert.
grant update (paid_by) on public.tasks to authenticated;

create or replace function public.tasks_guard_paid_by()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Pas de payeur : rien à vérifier. Passe aussi la mise à null faite par
  -- « on delete set null » quand le profil du payeur disparaît.
  if new.paid_by is null then
    return new;
  end if;

  -- Payeur inchangé sur la même personne aidée : on ne le revérifie pas. Un
  -- membre parti du cercle reste le payeur des dépenses qu'il a réglées.
  if tg_op = 'UPDATE'
     and new.paid_by is not distinct from old.paid_by
     and new.care_recipient_id = old.care_recipient_id then
    return new;
  end if;

  if not exists (
       select 1 from public.circle_members
        where care_recipient_id = new.care_recipient_id
          and profile_id = new.paid_by
          and joined_at is not null
     )
     and not exists (
       select 1 from public.care_recipients
        where id = new.care_recipient_id
          and created_by = new.paid_by
     ) then
    raise exception 'payer must be a member of the circle' using errcode = '23514';
  end if;

  return new;
end;
$$;

revoke all on function public.tasks_guard_paid_by() from public, anon, authenticated;

drop trigger if exists tasks_guard_paid_by_insert on public.tasks;
create trigger tasks_guard_paid_by_insert
  before insert on public.tasks
  for each row
  execute function public.tasks_guard_paid_by();

-- care_recipient_id n'est pas modifiable par l'API, mais un appel serveur le
-- pourrait : changer de personne aidée revérifie le payeur.
drop trigger if exists tasks_guard_paid_by_update on public.tasks;
create trigger tasks_guard_paid_by_update
  before update of paid_by, care_recipient_id on public.tasks
  for each row
  execute function public.tasks_guard_paid_by();
