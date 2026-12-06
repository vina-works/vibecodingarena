-- Tests pgTAP du durcissement du bucket activity-photos
-- (migration 20261207100500_activity_photos_hardening.sql) :
-- - file_size_limit à 5 Mo et allowed_mime_types sans SVG/HTML ;
-- - lecture publique bloquée sur une activité annulée ou absente.
begin;
select plan(6);

select is(
  (select file_size_limit from storage.buckets where id = 'activity-photos'),
  5242880::bigint,
  'Le bucket activity-photos borne la taille des fichiers à 5 Mo'
);

select is(
  (select allowed_mime_types from storage.buckets where id = 'activity-photos'),
  array['image/jpeg', 'image/png', 'image/webp']::text[],
  'Le bucket activity-photos n''autorise que JPEG, PNG et WebP'
);

insert into auth.users (id, email, raw_user_meta_data) values
  ('15000000-0000-0000-0000-0000000000d4', 'dave-photo@example.test', '{"display_name":"Dave"}');

insert into public.organizations (id, name, type, address) values
  ('25000000-0000-0000-0000-000000000003', 'Club C', 'association', '3 rue C, Lille');

insert into public.activities (
  id, organization_id, title, description, starts_at, ends_at, location, capacity, theme, cancelled_at
) values
  (
    '35000000-0000-0000-0000-000000000010',
    '25000000-0000-0000-0000-000000000003',
    'Atelier actif',
    'Desc',
    now() + interval '1 day',
    now() + interval '1 day 2 hours',
    'Salle C',
    10,
    'Jeux',
    null
  ),
  (
    '35000000-0000-0000-0000-000000000011',
    '25000000-0000-0000-0000-000000000003',
    'Atelier annulé',
    'Desc',
    now() + interval '2 days',
    now() + interval '2 days 2 hours',
    'Salle C',
    10,
    'Jeux',
    now()
  );

insert into storage.objects (bucket_id, name) values
  ('activity-photos', '35000000-0000-0000-0000-000000000010/active.jpg'),
  ('activity-photos', '35000000-0000-0000-0000-000000000011/cancelled.jpg'),
  ('activity-photos', '35000000-0000-0000-0000-000000000099/orphan.jpg');

-- Activité active : lisible en anon.
set local role anon;
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000010/active.jpg'),
  1,
  'Le public lit la photo d''une activité active'
);

-- Activité annulée : bloquée en anon.
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000011/cancelled.jpg'),
  0,
  'Le public ne lit pas la photo d''une activité annulée (anon)'
);

-- Activité annulée : bloquée en authenticated.
reset role;
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000011/cancelled.jpg'),
  0,
  'Un utilisateur connecté ne lit pas la photo d''une activité annulée'
);

-- Activité supprimée / absente : bloquée en anon.
reset role;
set local role anon;
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000099/orphan.jpg'),
  0,
  'Le public ne lit pas la photo d''une activité supprimée ou inexistante'
);

select * from finish();
rollback;
