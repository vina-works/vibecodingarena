-- Le titre d'une nouvelle et la lecture par le compte Aîné lié (#35).
--
-- journal_entries est le journal EHPAD existant (#38) : une nouvelle par résident,
-- publiée par le personnel. AIN-05 ne crée pas de second modèle.
-- Il manquait un titre court, distinct du corps, et une politique de lecture pour
-- le compte lié, qui n'est ni dans le cercle ni dans le personnel.

alter table public.journal_entries
  add column if not exists title text
  check (title is null or char_length(title) between 1 and 120);

-- Le personnel peut corriger un titre, comme le reste d'une nouvelle.
grant update (title) on public.journal_entries to authenticated;

-- L'EHPAD actuel de la personne aidée liée au compte connecté, ou null.
create or replace function public.my_care_recipient_ehpad_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select ehpad_id from public.care_recipients where account_id = (select auth.uid());
$$;

revoke all on function public.my_care_recipient_ehpad_id() from public, anon;
grant execute on function public.my_care_recipient_ehpad_id() to authenticated;

-- Le compte Aîné lié lit les nouvelles de sa fiche, dans son EHPAD actuel seulement.
-- Le cercle et le personnel gardent journal_entries_select, inchangée.
drop policy if exists "journal_entries_select_own_account" on public.journal_entries;
create policy "journal_entries_select_own_account"
  on public.journal_entries for select to authenticated
  using (
    care_recipient_id = public.my_care_recipient_id()
    and ehpad_id = public.my_care_recipient_ehpad_id()
  );
