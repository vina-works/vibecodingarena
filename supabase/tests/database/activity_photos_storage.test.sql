-- Tests pgTAP du bucket Storage activity-photos (migration
-- 20261205161500_activity_photos_storage.sql) : seule la structure qui porte
-- l'activité peut déposer, remplacer ou supprimer ses photos.
begin;
select plan(8);

insert into auth.users (id, email, raw_user_meta_data) values
  ('15000000-0000-0000-0000-0000000000a1', 'alice-photo@example.test', '{"display_name":"Alice"}'),
  ('15000000-0000-0000-0000-0000000000b2', 'bob-photo@example.test', '{"display_name":"Bob"}'),
  ('15000000-0000-0000-0000-0000000000c3', 'carol-photo@example.test', '{"display_name":"Carol"}');

insert into public.organizations (id, name, type, address) values
  ('25000000-0000-0000-0000-000000000001', 'Club A', 'association', '1 rue A, Lille'),
  ('25000000-0000-0000-0000-000000000002', 'Club B', 'association', '2 rue B, Lille');

insert into public.organization_staff (profile_id, organization_id) values
  ('15000000-0000-0000-0000-0000000000a1', '25000000-0000-0000-0000-000000000001'),
  ('15000000-0000-0000-0000-0000000000b2', '25000000-0000-0000-0000-000000000002');

insert into public.activities (
  id, organization_id, title, description, starts_at, ends_at, location, capacity, theme
) values (
  '35000000-0000-0000-0000-000000000001',
  '25000000-0000-0000-0000-000000000001',
  'Atelier A',
  'Desc',
  now() + interval '1 day',
  now() + interval '1 day 2 hours',
  'Salle A',
  10,
  'Jeux'
);

select is(
  (select public from storage.buckets where id = 'activity-photos'),
  true,
  'Le bucket activity-photos existe et est public'
);

-- Un compte sans structure (Carol) ne peut pas déposer de photo.
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('activity-photos', '35000000-0000-0000-0000-000000000001/carol.jpg')$$,
  '42501', null,
  'Un compte sans structure ne dépose pas dans activity-photos'
);

-- Un membre d'une autre structure (Bob, Club B) ne peut pas déposer dans l'activité du Club A.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('activity-photos', '35000000-0000-0000-0000-000000000001/bob.jpg')$$,
  '42501', null,
  'Bob (Club B) ne dépose pas dans le dossier du Club A'
);

-- Un membre du Club A (Alice) dépose une photo dans son activité.
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('activity-photos', '35000000-0000-0000-0000-000000000001/alice.jpg')$$,
  'Alice (Club A) dépose une photo dans son activité'
);

-- Lecture publique ouverte.
reset role;
set local role anon;
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000001/alice.jpg'),
  1,
  'Le public lit la photo publiée'
);

-- Bob (Club B) ne peut pas modifier la photo du Club A.
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
update storage.objects
   set metadata = '{"hack":true}'::jsonb
 where bucket_id = 'activity-photos'
   and name = '35000000-0000-0000-0000-000000000001/alice.jpg';

reset role;
select is(
  (select metadata->>'hack' from storage.objects
   where bucket_id = 'activity-photos'
     and name = '35000000-0000-0000-0000-000000000001/alice.jpg'),
  null,
  'Bob (Club B) ne peut pas modifier la photo du Club A'
);

-- Alice (Club A) peut remplacer sa photo (upsert).
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$update storage.objects set metadata = '{"ok":true}'::jsonb
    where bucket_id = 'activity-photos'
      and name = '35000000-0000-0000-0000-000000000001/alice.jpg'$$,
  'Alice (Club A) peut remplacer la photo de son activité'
);

-- La politique DELETE est bien bornée à l'activité de la structure
-- (storage.protect_delete interdit les DELETE SQL directs hors API Storage).
reset role;
select ok(
  exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'activity_photos_staff_delete'
      and cmd = 'DELETE'
      and qual like '%activities%'
      and qual like '%my_organization_id%'
  ),
  'La politique DELETE du bucket activity-photos filtre sur la structure propriétaire'
);

select * from finish();
rollback;
