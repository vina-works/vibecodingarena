-- Schéma d'accueil des activités et structures importées d'un fichier source.
--
-- Pourquoi : les agendas des mairies, des offices de tourisme et des
-- médiathèques arrivent par un import, pas par la saisie d'un compte. Il faut
-- pouvoir y reconnaître chaque ligne (identifiant externe, import rejouable),
-- accepter les types de structure qu'ils contiennent, ne pas inventer un nombre
-- de places que la source ne donne pas, et garder tarif, position et liens.
-- Ces champs ne s'écrivent que par l'import : aucun droit d'écriture pour l'app.

-- 1. Types de structure : les quatre d'origine, plus ceux des agendas importés.
alter table public.organizations
  drop constraint if exists organizations_type_check;

alter table public.organizations
  add constraint organizations_type_check
  check (type in (
    'association', 'ccas', 'ehpad', 'mairie',
    'office_tourisme', 'collectivite', 'lieu_culturel', 'mediatheque', 'autre'
  )) not valid;

alter table public.organizations
  validate constraint organizations_type_check;

-- create_organization reste réservée aux quatre types d'origine : un compte
-- n'a pas à se déclarer office de tourisme ou collectivité, ces types ne
-- naissent que de l'import. Le reste de la fonction est celui de
-- 20261205200000_organization_staff.sql.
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

  insert into public.organization_staff (profile_id, organization_id)
    values (caller, new_organization);

  return new_organization;
end;
$$;

revoke all on function public.create_organization(text, text, text) from public, anon;
grant execute on function public.create_organization(text, text, text) to authenticated;

-- 2. Identifiant externe : la clé de la ligne dans la source (MAIRIE-01004,
--    OA-3f2a...). L'import s'appuie dessus pour se rejouer sans doublon.
alter table public.organizations
  add column if not exists external_id text;

alter table public.organizations
  drop constraint if exists organizations_external_id_key;

alter table public.organizations
  add constraint organizations_external_id_key unique (external_id);

alter table public.organizations
  drop constraint if exists organizations_external_id_check;

alter table public.organizations
  add constraint organizations_external_id_check
  check (external_id is null or char_length(external_id) between 1 and 120);

alter table public.activities
  add column if not exists external_id text;

alter table public.activities
  drop constraint if exists activities_external_id_key;

alter table public.activities
  add constraint activities_external_id_key unique (external_id);

alter table public.activities
  drop constraint if exists activities_external_id_check;

alter table public.activities
  add constraint activities_external_id_check
  check (external_id is null or char_length(external_id) between 1 and 120);

-- 3. Places : la source ne les donne presque jamais. Vide = non communiqué ;
--    la borne de 1 à 500 reste, donc zéro place est toujours refusé.
alter table public.activities
  alter column capacity drop not null;

-- 4. Tarif, position et liens de l'activité importée.
alter table public.activities
  add column if not exists price_type text,
  add column if not exists price_eur numeric,
  add column if not exists latitude double precision,
  add column if not exists longitude double precision,
  add column if not exists registration_url text,
  add column if not exists source_url text;

alter table public.activities
  drop constraint if exists activities_price_type_check,
  drop constraint if exists activities_price_eur_check,
  drop constraint if exists activities_latitude_check,
  drop constraint if exists activities_longitude_check,
  drop constraint if exists activities_registration_url_check,
  drop constraint if exists activities_source_url_check;

alter table public.activities
  add constraint activities_price_type_check
    check (price_type is null or price_type in ('gratuit', 'payant', 'a_preciser')),
  add constraint activities_price_eur_check
    check (price_eur is null or price_eur >= 0),
  add constraint activities_latitude_check
    check (latitude is null or latitude between -90 and 90),
  add constraint activities_longitude_check
    check (longitude is null or longitude between -180 and 180),
  -- Un lien ne s'ouvre que s'il est en http(s) : jamais javascript: ni autre schéma.
  add constraint activities_registration_url_check
    check (registration_url is null or (char_length(registration_url) <= 500 and registration_url ~ '^https?://')),
  add constraint activities_source_url_check
    check (source_url is null or (char_length(source_url) <= 500 and source_url ~ '^https?://'));

-- 5. Droits : ces colonnes ne s'écrivent que par l'import (superutilisateur).
--    Le droit d'insertion de authenticated était global sur la table : il passe
--    à la liste des colonnes de l'app, sans les colonnes d'import. Une colonne
--    ajoutée plus tard reste donc fermée tant qu'on ne l'ouvre pas ici.
revoke insert on public.activities from authenticated;

grant insert (
  id, organization_id, title, description, starts_at, ends_at, location,
  capacity, theme, photos, created_at, step_free, companion_welcome, cancelled_at
) on public.activities to authenticated;
