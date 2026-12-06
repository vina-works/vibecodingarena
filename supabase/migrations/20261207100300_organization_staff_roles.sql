-- Rôles dans organization_staff : seuls les propriétaires ('owner') peuvent
-- ajouter ou retirer des membres, et le dernier propriétaire ne peut pas être
-- retiré (PR 5, faille HIGH sur add_organization_staff_by_email).

-- 1. Colonne role sur organization_staff.
alter table public.organization_staff
  add column if not exists role text not null default 'agent'
  check (role in ('owner', 'agent'));

-- 2. Rétrofit : le membre le plus ancien de chaque structure sans propriétaire
--    passe en 'owner' pour ne bloquer aucune structure existante.
update public.organization_staff os
set role = 'owner'
where os.profile_id in (
  select distinct on (organization_id) profile_id
  from public.organization_staff
  order by organization_id, created_at asc, profile_id asc
)
and not exists (
  select 1
  from public.organization_staff existing_owner
  where existing_owner.organization_id = os.organization_id
    and existing_owner.role = 'owner'
);

-- 3. Le créateur d'une structure devient 'owner'.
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

  insert into public.organization_staff (profile_id, organization_id, role)
    values (caller, new_organization, 'owner');

  return new_organization;
end;
$$;

revoke all on function public.create_organization(text, text, text) from public, anon;
grant execute on function public.create_organization(text, text, text) to authenticated;

-- 4. Seul un 'owner' peut rattacher un collègue, qui reçoit le rôle 'agent'.
create or replace function public.add_organization_staff_by_email(p_email text)
returns table (
  profile_id uuid,
  display_name text,
  email text,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller           uuid := (select auth.uid());
  v_org_id         uuid := public.my_organization_id();
  v_caller_role    text;
  v_clean_email    text := lower(trim(coalesce(p_email, '')));
  v_target_id      uuid;
  v_display_name   text;
  v_email          text;
  v_existing_org   uuid;
  v_joined_at      timestamptz;
begin
  if caller is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if v_org_id is null then
    raise exception 'not attached to an organization' using errcode = '42501';
  end if;

  select os.role
    into v_caller_role
    from public.organization_staff os
    where os.profile_id = caller
      and os.organization_id = v_org_id;

  if v_caller_role is distinct from 'owner' then
    raise exception 'only organization owner can add staff' using errcode = '42501';
  end if;

  select p.id, p.display_name, p.email
    into v_target_id, v_display_name, v_email
    from public.profiles p
    where lower(p.email) = v_clean_email
    for update;

  if not found then
    raise exception 'account not found' using errcode = 'P0002';
  end if;

  select os.organization_id
    into v_existing_org
    from public.organization_staff os
    where os.profile_id = v_target_id;

  if found then
    if v_existing_org = v_org_id then
      raise exception 'already member of this organization' using errcode = '23505';
    end if;
    raise exception 'already attached to an organization' using errcode = '42501';
  end if;

  insert into public.organization_staff (profile_id, organization_id, role)
    values (v_target_id, v_org_id, 'agent')
    returning organization_staff.created_at into v_joined_at;

  return query select v_target_id, v_display_name, v_email, v_joined_at;
end;
$$;

revoke all on function public.add_organization_staff_by_email(text) from public, anon;
grant execute on function public.add_organization_staff_by_email(text) to authenticated;

-- 5. Retrait d'un membre par un 'owner', en interdisant de retirer le dernier 'owner'.
create or replace function public.remove_organization_staff(p_profile_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller        uuid := (select auth.uid());
  v_org_id      uuid := public.my_organization_id();
  v_caller_role text;
  v_target_role text;
  v_owner_count int;
begin
  if caller is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if v_org_id is null then
    raise exception 'not attached to an organization' using errcode = '42501';
  end if;

  -- Verrouille les lignes de la structure pour éviter que deux owners se
  -- retirent simultanément en laissant la structure sans propriétaire.
  perform 1
    from public.organization_staff os
    where os.organization_id = v_org_id
    for update;

  select os.role
    into v_caller_role
    from public.organization_staff os
    where os.profile_id = caller
      and os.organization_id = v_org_id;

  if v_caller_role is distinct from 'owner' then
    raise exception 'only organization owner can remove staff' using errcode = '42501';
  end if;

  select os.role
    into v_target_role
    from public.organization_staff os
    where os.profile_id = p_profile_id
      and os.organization_id = v_org_id;

  if not found then
    raise exception 'staff member not found' using errcode = 'P0002';
  end if;

  if v_target_role = 'owner' then
    select count(*)::int
      into v_owner_count
      from public.organization_staff os
      where os.organization_id = v_org_id
        and os.role = 'owner';

    if v_owner_count <= 1 then
      raise exception 'cannot remove the last organization owner' using errcode = '42501';
    end if;
  end if;

  delete from public.organization_staff os
    where os.profile_id = p_profile_id
      and os.organization_id = v_org_id;
end;
$$;

revoke all on function public.remove_organization_staff(uuid) from public, anon;
grant execute on function public.remove_organization_staff(uuid) to authenticated;
