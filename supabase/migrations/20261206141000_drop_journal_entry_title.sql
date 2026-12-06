-- Retire le titre d'une nouvelle (#35).
--
-- La migration 20261206131000 avait ajouté journal_entries.title, que le ticket
-- ne demande pas : une nouvelle se présente par sa date. Cette migration défait
-- seulement le titre. La lecture par le compte Aîné lié (fonction
-- my_care_recipient_ehpad_id et politique journal_entries_select_own_account)
-- reste telle que la migration 20261206131000 l'a posée.

-- Le droit de mise à jour d'abord, puis la colonne (et sa contrainte check avec elle).
revoke update (title) on public.journal_entries from authenticated;

-- squawk refuse par défaut un drop column, qui casse le code encore déployé qui
-- lirait la colonne. Ici, c'est le but du ticket (#35) : cette PR retire `title`
-- de tous les `select` et de l'insert, et la migration passe hors trafic sur la
-- pile tenkko, avec la nouvelle version de l'app.
-- squawk-ignore ban-drop-column
alter table public.journal_entries drop column if exists title;
