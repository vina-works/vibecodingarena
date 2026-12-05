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

