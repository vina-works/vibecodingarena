-- Le numéro SOS : le compte Aîné appelle son aidant principal (#111, suite
-- d'AIN-03 #33).
--
-- Décisions de Terence (#33, 5 décembre) : le bouton SOS appelle l'aidant
-- principal seul, et son numéro n'est visible que s'il l'a choisi. Le choix est
-- donc décoché par défaut, et le numéro d'un simple membre n'est jamais rendu.
--
-- Le choix vaut pour un cercle, pas pour le profil entier. Sinon, accepter
-- d'être appelé par sa mère ouvrirait son numéro à tout cercle où l'on entre :
-- un aidant principal qui invite quelqu'un, le passe principal et connaît le mot
-- de passe du compte Aîné (il le crée, #96) lirait ce numéro.
--
-- phone reste illisible en direct (voir 20261205150000_domain_schema_and_rls.sql) :
-- le compte Aîné n'est pas membre du cercle, il ne lit ni circle_members ni le
-- profil de sa famille. Une fonction security definer lui rend une seule ligne,
-- calculée côté base, sans ouvrir de colonne ni de politique.

-- 1. Le choix de partage, une fois par cercle.
alter table public.circle_members
  add column if not exists phone_shared_with_elder boolean not null default false;

-- Le droit de lecture de circle_members couvre déjà la table entière. L'update
-- est accordé colonne par colonne : on ajoute la nouvelle.
grant update (phone_shared_with_elder) on public.circle_members to authenticated;

-- 2. Seul le membre lui-même coche ou décoche son choix. La politique
--    circle_members_update laisse tout membre du cercle modifier une ligne, et
--    l'insert est accordé sur toute la table : sans cette garde, l'aidant
--    principal cocherait le choix d'un autre, ou l'inviterait déjà coché.
--    Un appel serveur sans compte (Edge Function, migration) n'est pas concerné.
--    Le choix ne change pas avec le rôle : il porte sur ce cercle, quel que soit
--    le rôle qu'on y tient.
create or replace function public.circle_members_guard_phone_shared()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
begin
  if caller is null or new.profile_id = caller then
    return new;
  end if;

  if (tg_op = 'INSERT' and new.phone_shared_with_elder)
     or (tg_op = 'UPDATE'
         and new.phone_shared_with_elder is distinct from old.phone_shared_with_elder) then
    raise exception 'only the member can share their phone' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.circle_members_guard_phone_shared() from public, anon, authenticated;

drop trigger if exists circle_members_guard_phone_shared on public.circle_members;
create trigger circle_members_guard_phone_shared
  before insert or update of phone_shared_with_elder on public.circle_members
  for each row
  execute function public.circle_members_guard_phone_shared();

-- 3. Le nom et le numéro de l'aidant principal de la personne aidée liée au
--    compte connecté, s'il a choisi de le partager dans ce cercle. Aucune ligne
--    sinon, et aucune pour un compte qui n'est pas un compte Aîné.
--    Un aidant principal qui n'a pas encore rejoint le cercle (joined_at null)
--    n'est pas rendu. S'il y en a plusieurs à partager un numéro, on rend celui
--    entré le premier dans le cercle.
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
   and cm.phone_shared_with_elder
  join public.profiles p on p.id = cm.profile_id
  where cr.account_id = (select auth.uid())
    and nullif(btrim(p.phone), '') is not null
  order by cm.joined_at, cm.id
  limit 1;
$$;

revoke all on function public.my_sos_contact() from public, anon;
grant execute on function public.my_sos_contact() to authenticated;
