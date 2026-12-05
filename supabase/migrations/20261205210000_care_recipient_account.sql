-- Le compte Aîné lié : le compte avec lequel la personne aidée se connecte à
-- l'app Aîné (#95, suite d'AIN-01 #31).
--
-- Pourquoi : la famille crée ce compte pour son proche (décision de Terence,
-- 5 décembre). Créer un compte pour quelqu'un d'autre demande la clé service,
-- qui ne va jamais dans une app : c'est l'Edge Function create-elder-account
-- (#96) qui crée le compte puis remplit account_id. Aucun compte connecté ne
-- l'écrit par l'API, pas même l'aidant principal : sinon n'importe qui se lierait
-- à la fiche d'une personne aidée et la lirait, ou détacherait son vrai compte.
--
-- Le compte lié lit sa propre fiche, et rien d'autre : il n'est pas membre du
-- cercle (is_in_circle), donc il ne modifie pas la fiche et ne lit ni les tâches
-- ni les inscriptions. Accepter ou refuser une inscription viendra avec AIN-04 (#34).

-- 1. La colonne. Un compte est lié à une personne aidée au plus (unique), et
--    une personne aidée à un compte au plus. Si le compte disparaît, la fiche
--    reste et perd seulement son lien.
-- squawk demande un index unique créé à part puis attaché : la table est petite
-- et la migration passe hors trafic sur la pile tenkko (voir .squawk.toml).
alter table public.care_recipients
  -- squawk-ignore disallowed-unique-constraint
  add column if not exists account_id uuid unique references public.profiles (id) on delete set null;

-- 2. Les droits d'écriture, colonne par colonne. Le droit d'insert était donné
--    sur toute la table : un droit de table couvre aussi toute colonne ajoutée
--    plus tard, account_id compris. On le remplace par la liste des colonnes
--    d'avant, inchangée. Une colonne ajoutée plus tard reste ainsi hors d'atteinte
--    tant qu'on ne l'ajoute pas ici. L'update était déjà limité à
--    (full_name, birth_date, ehpad_id, interests) : account_id n'y entre pas.
revoke insert on public.care_recipients from authenticated;
grant insert (id, full_name, birth_date, ehpad_id, interests, created_by, created_at)
  on public.care_recipients to authenticated;

-- 3. La personne aidée liée au compte connecté, ou null. Security definer : les
--    politiques des autres tables (AIN-02 à AIN-05) l'appelleront sans dépendre
--    de la RLS de care_recipients, et sans risque de récursion entre politiques.
create or replace function public.my_care_recipient_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from public.care_recipients where account_id = (select auth.uid());
$$;

revoke all on function public.my_care_recipient_id() from public, anon;
grant execute on function public.my_care_recipient_id() to authenticated;

-- 4. Le compte lié lit sa propre fiche. Une politique à part, qui s'ajoute à
--    care_recipients_select : les lectures du cercle et de l'EHPAD ne changent pas.
drop policy if exists "care_recipients_select_linked_account" on public.care_recipients;
create policy "care_recipients_select_linked_account"
  on public.care_recipients for select to authenticated
  using (account_id = (select auth.uid()));
