-- Le compte Aîné lié lit le journal de sa propre journée (AIN-02, #32).
-- Il n'est pas membre du cercle (voir 20261205210000_care_recipient_account.sql),
-- donc journal_entries_select ne lui rend rien. Cette politique ajoute la seule
-- lecture dont le récap vocal a besoin. Les politiques d'écriture existantes
-- continuent d'exiger l'EHPAD : le compte lié ne publie, ne modifie ni ne supprime.
drop policy if exists "journal_entries_select_own_account" on public.journal_entries;
create policy "journal_entries_select_own_account"
  on public.journal_entries for select to authenticated
  using (care_recipient_id = public.my_care_recipient_id());
