-- #118 : seule une dépense a un payeur.
--
-- tasks.paid_by (20261205230000) ne vaut que pour une tâche de type depense.
-- L'app ne le pose que sur une dépense ; la base le garantit pour tout appel,
-- API, seed ou Edge Function. Qui pose le payeur ne change pas : tout membre
-- du cercle (politique tasks_update, trigger tasks_guard_paid_by).
--
-- Passer une dépense payée à un autre type est refusé, plutôt que d'effacer le
-- payeur en silence : retirer un payeur est un geste à faire exprès
-- (paid_by = null dans la même requête).

-- Une ligne posée avant cette règle ferait échouer la contrainte : on retire
-- le payeur des tâches qui ne sont pas des dépenses. Aucune n'est attendue,
-- l'app n'en écrit pas.
update public.tasks
   set paid_by = null
 where paid_by is not null
   and type <> 'depense';

-- squawk demande d'ajouter la contrainte en not valid puis de la valider dans
-- une autre transaction : la migration tient en une seule, et la table est
-- petite, migrée hors trafic sur la pile tenkko (voir .squawk.toml). L'ajout
-- direct vérifie toutes les lignes, celles d'avant comprises.
alter table public.tasks
  -- squawk-ignore constraint-missing-not-valid
  add constraint tasks_paid_by_expense_only
  check (paid_by is null or type = 'depense');
