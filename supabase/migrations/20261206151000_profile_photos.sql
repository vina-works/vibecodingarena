-- Photo de profil : un portrait pour chaque compte (profiles) et pour chaque
-- personne aidée (care_recipients).
--
-- Pourquoi : les écrans posent un visage à côté de chaque prénom (cercle, fil,
-- fiche « Qui est-ce ? »). Pour une mémoire qui flanche, le visage dit qui est
-- qui mieux que le prénom.
--
-- Rangement : bucket privé profile-photos, un dossier par personne, nommé par
-- son id (<id>/photo.jpg). La colonne photo_path garde ce chemin. Une contrainte
-- impose que le chemin commence par l'id de la ligne : on ne peut pas pointer
-- vers la photo de quelqu'un d'autre.

-- 1. Les colonnes.
alter table public.profiles
  add column if not exists photo_path text
  constraint profiles_photo_path_own_folder check (
    photo_path is null
    or (split_part(photo_path, '/', 1) = id::text
        and photo_path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,80}$')
  );

alter table public.care_recipients
  add column if not exists photo_path text
  constraint care_recipients_photo_path_own_folder check (
    photo_path is null
    or (split_part(photo_path, '/', 1) = id::text
        and photo_path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,80}$')
  );

-- 2. Les droits, colonne par colonne. Le select de profiles est une liste de
--    colonnes : la nouvelle n'y entre que par ce grant. Chacun change sa photo
--    (profiles_update_own), le cercle change celle de la personne aidée
--    (politique d'update déjà en place sur care_recipients).
grant select (photo_path) on public.profiles to authenticated;
grant update (photo_path) on public.profiles to authenticated;
grant update (photo_path) on public.care_recipients to authenticated;

-- 3. Le bucket, privé : une photo de famille ne se lit pas sans compte.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-photos', 'profile-photos', false, 2097152,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- 4. Qui lit un dossier : la personne elle-même, qui partage un cercle avec
--    elle, le cercle d'une personne aidée et son compte Aîné lié. Security
--    definer : la politique ne dépend pas de la RLS des tables qu'elle consulte.
create or replace function public.can_read_profile_photo(folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select folder = (select auth.uid())::text
    or exists (
      select 1 from public.profiles p
      where p.id::text = folder and public.shares_circle_with(p.id)
    )
    or exists (
      select 1 from public.care_recipients cr
      where cr.id::text = folder
        and (public.is_in_circle(cr.id) or cr.account_id = (select auth.uid()))
        -- Un id de personne aidée se choisit à l'insert : un dossier qui est
        -- l'id d'un profil reste celui du profil, jamais celui d'une fiche.
        and not exists (select 1 from public.profiles p where p.id = cr.id)
    );
$$;

revoke all on function public.can_read_profile_photo(text) from public, anon;
grant execute on function public.can_read_profile_photo(text) to authenticated;

-- 5. Qui écrit dans un dossier : la personne elle-même, et le cercle pour la
--    personne aidée. Le compte Aîné lié ne change pas sa photo, comme il ne
--    change pas sa fiche.
create or replace function public.can_write_profile_photo(folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select folder = (select auth.uid())::text
    or exists (
      select 1 from public.care_recipients cr
      where cr.id::text = folder and public.is_in_circle(cr.id)
        -- Un id de personne aidée se choisit à l'insert : un dossier qui est
        -- l'id d'un profil reste celui du profil, jamais celui d'une fiche.
        and not exists (select 1 from public.profiles p where p.id = cr.id)
    );
$$;

revoke all on function public.can_write_profile_photo(text) from public, anon;
grant execute on function public.can_write_profile_photo(text) to authenticated;

drop policy if exists "profile_photos_read" on storage.objects;
create policy "profile_photos_read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'profile-photos'
    and public.can_read_profile_photo((storage.foldername(name))[1])
  );

drop policy if exists "profile_photos_insert" on storage.objects;
create policy "profile_photos_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'profile-photos'
    and public.can_write_profile_photo((storage.foldername(name))[1])
  );

drop policy if exists "profile_photos_update" on storage.objects;
create policy "profile_photos_update"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'profile-photos'
    and public.can_write_profile_photo((storage.foldername(name))[1])
  )
  with check (
    bucket_id = 'profile-photos'
    and public.can_write_profile_photo((storage.foldername(name))[1])
  );

drop policy if exists "profile_photos_delete" on storage.objects;
create policy "profile_photos_delete"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'profile-photos'
    and public.can_write_profile_photo((storage.foldername(name))[1])
  );
