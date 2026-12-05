-- Bucket Supabase Storage pour les photos d'activités publiées par les structures.
insert into storage.buckets (id, name, public)
values ('activity-photos', 'activity-photos', true)
on conflict (id) do nothing;

drop policy if exists "activity_photos_public_read" on storage.objects;
create policy "activity_photos_public_read"
  on storage.objects for select to public
  using (bucket_id = 'activity-photos');

drop policy if exists "activity_photos_staff_insert" on storage.objects;
create policy "activity_photos_staff_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'activity-photos'
    and public.my_organization_id() is not null
  );

drop policy if exists "activity_photos_staff_delete" on storage.objects;
create policy "activity_photos_staff_delete"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'activity-photos'
    and public.my_organization_id() is not null
  );
