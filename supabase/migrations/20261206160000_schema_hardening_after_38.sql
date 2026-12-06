-- Durcissement du schéma métier après #38 (ticket #83).
-- 1. task_belongs_to_care_recipient reste dans le cercle.
-- 2. Le type de structure devient non modifiable et is_my_resident exige un EHPAD.
-- 3. Les suppressions de comptes passent en SET NULL sur les données partagées.

-- 1. task_belongs_to_care_recipient reste dans le cercle.
-- La fonction est une RPC ouverte à tout compte connecté et confirmait
-- l'appartenance d'une tâche à partir de deux identifiants. Ses seuls appelants
-- légitimes sont les politiques de registrations, qui n'ouvrent l'insertion
-- qu'aux membres du cercle ou au personnel qui héberge la personne aidée. Le
-- personnel ne peut pas créer de tâche pour un résident (tasks_insert exige
-- is_in_circle). Le cercle est donc la seule voie réelle.
create or replace function public.task_belongs_to_care_recipient(target_task uuid, target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tasks
    where id = target_task
      and care_recipient_id = target_care_recipient
  )
  and public.is_in_circle(target_care_recipient);
$$;

-- 2. Le type de structure ne bouge plus, et is_my_resident exige un EHPAD.
-- Le personnel conserve la mise à jour de name et address mais ne peut plus
-- altérer le type de sa structure une fois celle-ci créée.
revoke update (type) on public.organizations from authenticated;

-- Une association déclarée comme EHPAD écrivait dans le journal (et les Carnets
-- du mois) d'une personne dont la famille avait choisi un EHPAD. La fonction
-- sert le journal et monthly_recaps : exiger o.type = 'ehpad' les couvre tous
-- les deux, sans toucher aux politiques.
create or replace function public.is_my_resident(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.care_recipients cr
    join public.organizations o on o.id = cr.ehpad_id
    where cr.id = target_care_recipient
      and cr.ehpad_id = public.my_organization_id()
      and o.type = 'ehpad'
  );
$$;

-- 3. Suppressions : set null au lieu de cascade.
-- squawk signale le drop not null, le drop constraint et l'absence de not valid :
-- chaque suppression est le but du ticket #83 (la ligne doit survivre à la
-- suppression du compte), et les tables sont petites avec une migration qui passe
-- hors trafic sur la pile tenkko (voir .squawk.toml).
-- Une tâche du planning survit à la suppression du compte qui l'a créée pour que
-- le reste du cercle conserve le planning. La politique d'insertion exige
-- toujours auth.uid() : la colonne devient nullable sans ouvrir les droits.
-- squawk-ignore ban-drop-not-null
alter table public.tasks alter column created_by drop not null;
-- squawk-ignore ban-drop-constraint
alter table public.tasks drop constraint if exists tasks_created_by_fkey;
-- squawk-ignore constraint-missing-not-valid
alter table public.tasks add constraint tasks_created_by_fkey
  foreign key (created_by) references public.profiles (id) on delete set null;

-- Une nouvelle du journal survit à la suppression du compte de son auteur pour
-- conserver la mémoire partagée avec la famille. La politique d'insertion exige
-- toujours auth.uid() : la colonne devient nullable sans ouvrir les droits.
-- squawk-ignore ban-drop-not-null
alter table public.journal_entries alter column author_id drop not null;
-- squawk-ignore ban-drop-constraint
alter table public.journal_entries drop constraint if exists journal_entries_author_id_fkey;
-- squawk-ignore constraint-missing-not-valid
alter table public.journal_entries add constraint journal_entries_author_id_fkey
  foreign key (author_id) references public.profiles (id) on delete set null;

-- Une inscription à une activité survit à la suppression du compte qui l'a
-- enregistrée afin de maintenir le suivi de la participation. La politique
-- d'insertion exige toujours auth.uid() : la colonne devient nullable sans
-- ouvrir les droits.
-- squawk-ignore ban-drop-not-null
alter table public.registrations alter column registered_by drop not null;
-- squawk-ignore ban-drop-constraint
alter table public.registrations drop constraint if exists registrations_registered_by_fkey;
-- squawk-ignore constraint-missing-not-valid
alter table public.registrations add constraint registrations_registered_by_fkey
  foreign key (registered_by) references public.profiles (id) on delete set null;

-- La personne aidée et son cercle survivent à la suppression du compte de son
-- créateur. La fiche peut ainsi subsister sans créateur, et sans membre si le
-- créateur était le seul. Le compte Aîné lié garde la lecture
-- (care_recipients_select_own_account), et la structure qui héberge
-- (ehpad_id = my_organization_id()) ou qui a une inscription non refusée
-- (is_registered_in_my_org) garde la lecture via care_recipients_select.
-- Seule la ligne circle_members du créateur disparaît avec son profil ; les
-- autres membres restent et gardent la lecture, l'écriture et la suppression
-- par is_in_circle(id). Si le créateur était le seul membre, la fiche reste
-- orpheline, et plus personne n'y accède par le cercle. Choix assumé du
-- ticket : mieux vaut une fiche orpheline qu'une fiche effacée avec le compte.
-- La politique d'insertion exige toujours auth.uid() : la colonne devient
-- nullable sans ouvrir les droits.
-- squawk-ignore ban-drop-not-null
alter table public.care_recipients alter column created_by drop not null;
-- squawk-ignore ban-drop-constraint
alter table public.care_recipients drop constraint if exists care_recipients_created_by_fkey;
-- squawk-ignore constraint-missing-not-valid
alter table public.care_recipients add constraint care_recipients_created_by_fkey
  foreign key (created_by) references public.profiles (id) on delete set null;
