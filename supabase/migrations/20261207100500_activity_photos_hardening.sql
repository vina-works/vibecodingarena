-- Durcissement du bucket activity-photos :
-- 1. Borne la taille des fichiers à 5 Mo (5242880 octets) et restreint aux
--    formats d'images raster sûrs (bloque SVG et HTML).
-- 2. Restreint la lecture publique aux photos d'activités existantes et non
--    annulées (cancelled_at is null).

update storage.buckets
set
  file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'activity-photos';

-- Vérifie qu'un dossier correspond à une activité existante et non annulée.
-- security definer permet à la politique publique (rôle anon inclus) de vérifier
-- public.activities sans ouvrir de droit select direct sur la table.
create or replace function public.is_active_activity_photo(activity_folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.activities a
    where a.id::text = activity_folder
      and a.cancelled_at is null
  );
$$;

revoke all on function public.is_active_activity_photo(text) from public;
grant execute on function public.is_active_activity_photo(text) to anon, authenticated;

drop policy if exists "activity_photos_public_read" on storage.objects;
create policy "activity_photos_public_read"
  on storage.objects for select to public
  using (
    bucket_id = 'activity-photos'
    and public.is_active_activity_photo((storage.foldername(name))[1])
  );
