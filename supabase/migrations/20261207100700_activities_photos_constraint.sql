-- Garde SQL sur public.activities.photos (audit CybeDefend p.4) :
-- limite le nombre de photos à 20 et n'accepte que des chemins relatifs
-- <uuid>/<fichier> (ou activity-photos/<uuid>/<fichier>) ou des URLs https://
-- valides sans identifiants, sans traversée de chemin ni caractères spéciaux.

create or replace function public.is_valid_activity_photo(photo text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select
    photo is not null
    and char_length(photo) between 1 and 500
    and position('..' in photo) = 0
    and position('%' in photo) = 0
    and position('\' in photo) = 0
    and position('?' in photo) = 0
    and position('#' in photo) = 0
    and photo !~ '[[:cntrl:][:space:]]'
    and (
      photo ~ '^(activity-photos/)?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[A-Za-z0-9_-][A-Za-z0-9._-]*$'
      or photo ~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]?#]*)?$'
    );
$$;

create or replace function public.is_valid_activity_photos(photos text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select
    photos is not null
    and cardinality(photos) <= 20
    and not exists (
      select 1
      from unnest(photos) as p
      where not public.is_valid_activity_photo(p)
    );
$$;

-- Nettoyage défensif d'éventuelles lignes déjà présentes avant la contrainte.
update public.activities
set photos = coalesce(
  array(
    select p
    from unnest(photos) as p
    where public.is_valid_activity_photo(p)
    limit 20
  ),
  '{}'::text[]
)
where photos is null
   or not public.is_valid_activity_photos(photos);

-- squawk demande d'ajouter la contrainte en not valid puis de la valider dans
-- une seconde transaction : la table est petite et migrée hors trafic sur la
-- pile tenkko (voir .squawk.toml).
alter table public.activities
  -- squawk-ignore constraint-missing-not-valid
  add constraint activities_photos_valid
  check (public.is_valid_activity_photos(photos));
