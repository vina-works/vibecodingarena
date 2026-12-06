-- Nettoie les métadonnées Storage du bucket `activity-photos` lorsqu'une
-- activité est supprimée (audit CybeDefend p.16 : éviter les objets orphelins).
--
-- Supabase Storage protège `storage.objects` via `storage.protect_delete()`, qui
-- refuse tout `DELETE` SQL direct sauf si `storage.allow_delete_query = 'true'`
-- sur la transaction courante. La fonction active ce paramètre le temps de la
-- suppression puis le restaure. Note : cette suppression retire les lignes de
-- `storage.objects` ; le nettoyage des fichiers binaires sous-jacents reste du
-- ressort de l'API Storage ou d'une tâche asynchrone dédiée.

create or replace function public.cleanup_activity_photos_on_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  previous_allow_delete text := current_setting('storage.allow_delete_query', true);
begin
  perform set_config('storage.allow_delete_query', 'true', true);

  delete from storage.objects
  where bucket_id = 'activity-photos'
    and (storage.foldername(name))[1] = old.id::text;

  perform set_config(
    'storage.allow_delete_query',
    coalesce(previous_allow_delete, ''),
    true
  );

  return null;
exception
  when others then
    perform set_config(
      'storage.allow_delete_query',
      coalesce(previous_allow_delete, ''),
      true
    );
    raise;
end;
$$;

-- Seul le trigger appelle cette fonction.
revoke all on function public.cleanup_activity_photos_on_delete() from public, anon, authenticated;

drop trigger if exists activities_cleanup_photos_on_delete on public.activities;
create trigger activities_cleanup_photos_on_delete
  after delete on public.activities
  for each row
  execute function public.cleanup_activity_photos_on_delete();
