-- Rétablit le contrôle de type de create_organization.
--
-- 20261207100300_organization_staff_roles.sql a redéfini la fonction à partir de
-- la version de 20261205200000 et a effacé le contrôle ajouté par
-- 20261206120000_activity_import_schema.sql : un compte pouvait de nouveau
-- créer une structure d'un type réservé à l'import (office_tourisme,
-- collectivite...). Cette migration remet le contrôle, en gardant le rôle
-- 'owner' donné au créateur.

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

  if p_type is null or p_type not in ('association', 'ccas', 'ehpad', 'mairie') then
    raise exception 'invalid organization type' using errcode = '22023';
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
