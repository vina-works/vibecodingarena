-- Tests pgTAP du nettoyage des photos Storage lors de la suppression d'une
-- activité (migration 20261207100800_activities_delete_cleanup_photos.sql).
begin;
select plan(5);

insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'alice-del-photo@example.test', '{"display_name":"Alice"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'bob-del-photo@example.test', '{"display_name":"Bob"}');

insert into public.organizations (id, name, type, address) values
  ('26000000-0000-0000-0000-000000000001', 'Club A', 'association', '1 rue A, Lille'),
  ('26000000-0000-0000-0000-000000000002', 'Club B', 'association', '2 rue B, Lille');

insert into public.organization_staff (profile_id, organization_id) values
  ('16000000-0000-0000-0000-0000000000a1', '26000000-0000-0000-0000-000000000001'),
  ('16000000-0000-0000-0000-0000000000b2', '26000000-0000-0000-0000-000000000002');

insert into public.activities (
  id, organization_id, title, description, starts_at, ends_at, location, capacity, theme
) values
  (
    '36000000-0000-0000-0000-000000000001',
    '26000000-0000-0000-0000-000000000001',
    'Atelier A',
    'Desc A',
    now() + interval '1 day',
    now() + interval '1 day 2 hours',
    'Salle A',
    10,
    'Jeux'
  ),
  (
    '36000000-0000-0000-0000-000000000002',
    '26000000-0000-0000-0000-000000000002',
    'Atelier B',
    'Desc B',
    now() + interval '2 days',
    now() + interval '2 days 2 hours',
    'Salle B',
    10,
    'Jeux'
  );

insert into storage.objects (bucket_id, name) values
  ('activity-photos', '36000000-0000-0000-0000-000000000001/photo1.jpg'),
  ('activity-photos', '36000000-0000-0000-0000-000000000001/photo2.jpg'),
  ('activity-photos', '36000000-0000-0000-0000-000000000002/photo1.jpg');

-- La fonction trigger n'est pas exécutable par anon ni authenticated.
select ok(
  not has_function_privilege('anon', 'public.cleanup_activity_photos_on_delete()', 'execute'),
  'anon ne peut pas appeler cleanup_activity_photos_on_delete'
);
select ok(
  not has_function_privilege('authenticated', 'public.cleanup_activity_photos_on_delete()', 'execute'),
  'authenticated ne peut pas appeler cleanup_activity_photos_on_delete'
);

-- Alice (Club A) supprime son activité Atelier A.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$delete from public.activities where id = '36000000-0000-0000-0000-000000000001'$$,
  'Alice (Club A) peut supprimer son activité Atelier A'
);

reset role;

-- Les photos d'Atelier A ont été supprimées.
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and (storage.foldername(name))[1] = '36000000-0000-0000-0000-000000000001'),
  0,
  'Les photos de Atelier A sont supprimées avec l''activité'
);

-- La photo d'Atelier B est intacte.
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and (storage.foldername(name))[1] = '36000000-0000-0000-0000-000000000002'),
  1,
  'Les photos des autres activités ne sont pas touchées'
);

select * from finish();
rollback;
