-- Gestion multi-comptes par structure (#133, WEB-07).
--
-- Pourquoi : jusqu'ici seule create_organization inscrivait le créateur dans
-- organization_staff. Une mairie, un CCAS, un EHPAD ou une association a
-- besoin de rattacher d'autres agents ou bénévoles tout en gardant
-- organization_staff fermé à tout INSERT direct depuis l'API publique.

-- 1. Lecture de l'équipe de sa propre structure.
create or replace function public.list_organization_staff()
returns table (
  profile_id uuid,
  display_name text,
  email text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select os.profile_id, p.display_name, p.email, os.created_at
  from public.organization_staff os
  join public.profiles p on p.id = os.profile_id
  where os.organization_id = public.my_organization_id()
  order by os.created_at asc;
$$;

revoke all on function public.list_organization_staff() from public, anon;
grant execute on function public.list_organization_staff() to authenticated;

-- 2. Rattachement d'un collègue existant par son e-mail à la structure de
--    l'appelant. Jamais d'INSERT direct sur organization_staff.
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

  insert into public.organization_staff (profile_id, organization_id)
    values (v_target_id, v_org_id)
    returning organization_staff.created_at into v_joined_at;

  return query select v_target_id, v_display_name, v_email, v_joined_at;
end;
$$;

revoke all on function public.add_organization_staff_by_email(text) from public, anon;
grant execute on function public.add_organization_staff_by_email(text) to authenticated;
