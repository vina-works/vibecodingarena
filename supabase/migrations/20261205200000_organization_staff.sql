-- Le rattachement d'un compte à sa structure quitte profiles (#85).
-- Pourquoi : une table appartient à une seule feature (règle 8 d'AGENTS.md).
-- profiles est la table de auth ; le rattachement est une donnée de la feature
-- structures. Il vit désormais dans organization_staff, que seule
-- create_organization écrit. Les droits de chaque rôle ne changent pas : les
-- politiques passent toujours par my_organization_id(), qui lit la nouvelle table.

-- 1. La table du rattachement : un compte, une structure au plus.
create table if not exists public.organization_staff (
  profile_id      uuid primary key references public.profiles (id) on delete cascade,
  organization_id uuid not null references public.organizations (id) on delete cascade,
  created_at      timestamptz not null default now()
);

alter table public.organization_staff enable row level security;

-- Aucune écriture par l'API : create_organization (security definer) reste la
-- seule voie de rattachement. Chacun lit sa propre ligne, rien de plus.
revoke all on public.organization_staff from anon, authenticated;
grant select on public.organization_staff to authenticated;

drop policy if exists "organization_staff_select_own" on public.organization_staff;
create policy "organization_staff_select_own"
  on public.organization_staff for select to authenticated
  using (profile_id = (select auth.uid()));

-- my_organization_id() passe par la clé primaire. Cet index sert au
-- on delete cascade depuis organizations et à lister le personnel d'une structure.
create index if not exists organization_staff_organization_id_idx
  on public.organization_staff (organization_id);

-- 2. Reprise des rattachements existants. Le bloc ne fait rien si la colonne
--    a déjà disparu, pour que la migration se relance sans erreur.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'organization_id'
  ) then
    insert into public.organization_staff (profile_id, organization_id)
      select id, organization_id
      from public.profiles
      where organization_id is not null
      on conflict (profile_id) do nothing;
  end if;
end
$$;

-- 3. Les fonctions lisent et écrivent la nouvelle table.
create or replace function public.my_organization_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select organization_id from public.organization_staff where profile_id = (select auth.uid());
$$;

revoke all on function public.my_organization_id() from public, anon;
grant execute on function public.my_organization_id() to authenticated;

-- Seul moyen de se rattacher à une structure : la créer. La structure et le
-- rattachement de son créateur naissent dans la même transaction, si bien
-- qu'aucun compte ne peut prendre une structure existante, même sans personnel.
create or replace function public.create_organization(p_name text, p_type text, p_address text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller           uuid := (select auth.uid());
  new_organization uuid;
begin
  if caller is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  -- Le verrou sur la ligne du profil empêche deux appels simultanés de créer
  -- deux structures dont une resterait sans personnel : le second attend, puis
  -- voit le rattachement du premier.
  perform 1
    from public.profiles
    where id = caller
    for update;

  if not found then
    raise exception 'profile not found' using errcode = '42501';
  end if;

  if exists (select 1 from public.organization_staff where profile_id = caller) then
    raise exception 'already attached to an organization' using errcode = '42501';
  end if;

  insert into public.organizations (name, type, address)
    values (p_name, p_type, p_address)
    returning id into new_organization;

  insert into public.organization_staff (profile_id, organization_id)
    values (caller, new_organization);

  return new_organization;
end;
$$;

revoke all on function public.create_organization(text, text, text) from public, anon;
grant execute on function public.create_organization(text, text, text) to authenticated;

-- 4. La colonne quitte profiles. Aucune politique, vue ni fonction ne la lit
--    plus : my_organization_id() et create_organization viennent d'être
--    réécrites, et les politiques passent par my_organization_id().
-- La garde évite qu'une relance échoue sur une colonne déjà supprimée.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'organization_id'
  ) then
    revoke select (organization_id) on public.profiles from authenticated;
  end if;
end
$$;

-- squawk refuse par défaut un drop column, qui casse le code encore déployé
-- qui lirait la colonne. Ici, c'est le but du ticket (#85) : aucun package
-- fusionné ne la lit, les rattachements sont copiés juste au-dessus, et la
-- migration passe hors trafic sur la pile tenkko.
-- squawk-ignore ban-drop-column
alter table public.profiles drop column if exists organization_id;
