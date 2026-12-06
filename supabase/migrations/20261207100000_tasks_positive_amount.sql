-- Montant strictement positif sur les dépenses uniquement.
--
-- tasks.amount ne vaut que pour une tâche de type depense et doit dépasser 0.
-- L'app ne permet plus d'en saisir un négatif ou nul ; la base le garantit
-- pour tout appel, API, seed ou Edge Function.

-- Une ligne posée avant cette règle ferait échouer la contrainte : on efface
-- le montant des tâches qui ne sont pas des dépenses ou dont le montant est
-- nul ou négatif.
update public.tasks
   set amount = null
 where amount is not null
   and (type <> 'depense' or amount <= 0);

-- squawk demande d'ajouter la contrainte en not valid puis de la valider dans
-- une autre transaction : la table est petite, migrée hors trafic sur la pile
-- tenkko (voir .squawk.toml). L'ajout direct vérifie toutes les lignes.
alter table public.tasks
  -- squawk-ignore constraint-missing-not-valid
  add constraint tasks_positive_amount
  check (amount is null or (type = 'depense' and amount > 0));
