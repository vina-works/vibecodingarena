-- La ville du proche (#28, FAM-18, partie 1).
--
-- Pourquoi : les suggestions d'activités (partie 2) croiseront les centres
-- d'intérêt de la personne aidée et sa ville (décision de Terence, 5 décembre).
-- Une ville en texte, facultative : ni adresse complète, ni géolocalisation.

-- 1. La colonne. Null tant que personne ne l'a saisie. Le check est posé avec la
--    colonne : elle est neuve, aucune ligne existante n'a de ville à vérifier.
alter table public.care_recipients
  add column if not exists city text check (char_length(city) between 2 and 100);

-- 2. Les droits d'écriture, colonne par colonne (voir
--    20261205210000_care_recipient_account.sql) : un droit de colonne s'ajoute
--    aux autres, sans toucher au reste de la liste. La politique d'insert garde
--    la création à son auteur (created_by), celle d'update réserve la
--    modification au cercle (is_in_circle) : ni le compte Aîné lié ni le
--    personnel de l'EHPAD ne changent la ville.
grant insert (city) on public.care_recipients to authenticated;
grant update (city) on public.care_recipients to authenticated;

-- 3. La lecture ne change pas : le select reste un droit de table. La ville est
--    lisible par tous ceux qui lisent déjà la fiche, dont la structure qui
--    accueille la personne aidée. Décision de Terence (5 décembre) : une ville
--    n'est pas une adresse, et les suggestions d'activités en ont besoin.
