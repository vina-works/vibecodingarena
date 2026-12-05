-- Fiche activité complète : accessibilité, édition et annulation (#129, WEB-03).
--
-- Pourquoi : selon la planche 6 des maquettes Simone, les structures précisent
-- si l'activité est de plain-pied et si l'accompagnant est bienvenu, et doivent
-- pouvoir modifier ou annuler une activité publiée sans la supprimer.

alter table public.activities
  add column if not exists step_free boolean not null default false;

alter table public.activities
  add column if not exists companion_welcome boolean not null default true;

alter table public.activities
  add column if not exists cancelled_at timestamptz;

-- Les politiques activities_update_staff réservent déjà l'update au personnel
-- de la structure organisatrice (my_organization_id()). On ouvre uniquement
-- les trois nouvelles colonnes à l'update authentifié.
grant update (step_free, companion_welcome, cancelled_at)
  on public.activities to authenticated;
