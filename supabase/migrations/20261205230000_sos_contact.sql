-- Le numéro SOS : le compte Aîné appelle son aidant principal (#111, suite
-- d'AIN-03 #33).
--
-- Décisions de Terence (#33, 5 décembre) : le bouton SOS appelle l'aidant
-- principal seul, et son numéro n'est visible que s'il l'a choisi. Le choix est
-- donc décoché par défaut, et le numéro d'un simple membre n'est jamais rendu.
--
-- phone reste illisible en direct (voir 20261205150000_domain_schema_and_rls.sql) :
-- le compte Aîné n'est pas membre du cercle, il ne lit ni circle_members ni le
-- profil de sa famille. Une fonction security definer lui rend une seule ligne,
-- calculée côté base, sans ouvrir de colonne ni de politique.

-- 1. Le choix de partage, sur le profil, à côté du numéro qu'il concerne.
alter table public.profiles
  add column if not exists phone_shared_with_elder boolean not null default false;

-- Chacun modifie et relit son propre choix (profiles_update_own et
-- profiles_select_own filtrent les lignes). Les membres du cercle voient aussi
-- ce booléen, pas le numéro.
grant update (phone_shared_with_elder) on public.profiles to authenticated;
grant select (phone_shared_with_elder) on public.profiles to authenticated;

-- 2. Le nom et le numéro de l'aidant principal de la personne aidée liée au
--    compte connecté, s'il a choisi de le partager. Aucune ligne sinon, et
--    aucune pour un compte qui n'est pas un compte Aîné.
--    Un aidant principal qui n'a pas encore rejoint le cercle (joined_at null)
--    n'est pas rendu. S'il y en a plusieurs, le plus ancien dans le cercle.
create or replace function public.my_sos_contact()
returns table (name text, phone text)
language sql
stable
security definer
set search_path = ''
as $$
  select
    coalesce(nullif(btrim(p.full_name), ''), p.display_name) as name,
    btrim(p.phone) as phone
  from public.care_recipients cr
  join public.circle_members cm
    on cm.care_recipient_id = cr.id
   and cm.role = 'principal'
   and cm.joined_at is not null
  join public.profiles p on p.id = cm.profile_id
  where cr.account_id = (select auth.uid())
    and p.phone_shared_with_elder
    and nullif(btrim(p.phone), '') is not null
  order by cm.joined_at, cm.id
  limit 1;
$$;

revoke all on function public.my_sos_contact() from public, anon;
grant execute on function public.my_sos_contact() to authenticated;
