-- Tests pgTAP de la photo de profil (migration 20261206151000_profile_photos.sql) :
-- colonnes photo_path, bucket privé profile-photos et ses politiques.
-- Antoine crée la fiche de Robert, Kate a rejoint son cercle, Carol n'en est
-- pas, et Robert se connecte avec son compte Aîné lié.
begin;
select plan(19);

insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'antoine-photo@example.test', '{"display_name":"Antoine"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'kate-photo@example.test', '{"display_name":"Kate"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'carol-photo@example.test', '{"display_name":"Carol"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'robert-photo@example.test', '{"display_name":"Robert"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'eve-photo@example.test', '{"display_name":"Eve"}');

insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('26000000-0000-0000-0000-000000000001', 'Robert', '16000000-0000-0000-0000-0000000000a1',
   '16000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'membre', now()),
  -- Eve est invitée mais n'a pas encore rejoint le cercle.
  ('26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000e5', 'membre', null);

insert into storage.objects (bucket_id, name) values
  ('profile-photos', '16000000-0000-0000-0000-0000000000a1/photo.jpg'),
  ('profile-photos', '26000000-0000-0000-0000-000000000001/photo.jpg');

select is(
  (select public from storage.buckets where id = 'profile-photos'),
  false,
  'Le bucket profile-photos existe et reste privé'
);

-- Un visiteur sans compte ne voit aucune photo.
set local role anon;
select is(
  (select count(*)::int from storage.objects where bucket_id = 'profile-photos'),
  0,
  'anon ne voit aucune photo de profil'
);
reset role;

-- Kate, membre du cercle.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos' and name like '16000000-0000-0000-0000-0000000000a1/%'),
  1,
  'Kate voit la photo d''Antoine, qui partage son cercle'
);
select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos' and name like '26000000-0000-0000-0000-000000000001/%'),
  1,
  'Kate voit la photo de Robert, la personne aidée de son cercle'
);
select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '26000000-0000-0000-0000-000000000001/nouvelle.jpg')$$,
  'Kate dépose une photo de Robert'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '16000000-0000-0000-0000-0000000000a1/kate.jpg')$$,
  '42501', null,
  'Kate ne dépose rien dans le dossier d''Antoine'
);
update public.care_recipients
  set photo_path = '26000000-0000-0000-0000-000000000001/nouvelle.jpg'
  where id = '26000000-0000-0000-0000-000000000001';
select is(
  (select photo_path from public.care_recipients where id = '26000000-0000-0000-0000-000000000001'),
  '26000000-0000-0000-0000-000000000001/nouvelle.jpg',
  'Kate change la photo de la fiche de Robert'
);

-- Carol, hors du cercle.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  (select count(*)::int from storage.objects where bucket_id = 'profile-photos'),
  0,
  'Carol, hors du cercle, ne voit aucune photo'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '26000000-0000-0000-0000-000000000001/carol.jpg')$$,
  '42501', null,
  'Carol ne dépose rien dans le dossier de Robert'
);
select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '16000000-0000-0000-0000-0000000000c3/photo.jpg')$$,
  'Carol dépose sa propre photo'
);

-- Robert, avec son compte Aîné lié.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos' and name like '26000000-0000-0000-0000-000000000001/%'),
  2,
  'Robert voit les photos de sa fiche'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '26000000-0000-0000-0000-000000000001/robert.jpg')$$,
  '42501', null,
  'Le compte Aîné ne change pas la photo de sa fiche'
);

-- Antoine et sa propre photo.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$update public.profiles
      set photo_path = '16000000-0000-0000-0000-0000000000a1/photo.jpg'
      where id = '16000000-0000-0000-0000-0000000000a1'$$,
  'Antoine pose sa photo de profil'
);
select throws_ok(
  $$update public.profiles
      set photo_path = '16000000-0000-0000-0000-0000000000b2/photo.jpg'
      where id = '16000000-0000-0000-0000-0000000000a1'$$,
  '23514', null,
  'Un profil ne pointe pas vers la photo de quelqu''un d''autre'
);

-- Kate lit le chemin de la photo d'Antoine, comme son nom.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select photo_path from public.profiles where id = '16000000-0000-0000-0000-0000000000a1'),
  '16000000-0000-0000-0000-0000000000a1/photo.jpg',
  'Kate lit le chemin de la photo d''Antoine'
);

-- Une invitée en attente ne voit pas encore les photos du cercle.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select count(*)::int from storage.objects where bucket_id = 'profile-photos'),
  0,
  'Eve, invitée en attente, ne voit aucune photo du cercle'
);

-- Carol crée une personne aidée qui porte l'id du profil d'Antoine : elle
-- n'obtient pas pour autant le dossier de la photo d'Antoine.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select lives_ok(
  $$insert into public.care_recipients (id, full_name, created_by)
    values ('16000000-0000-0000-0000-0000000000a1', 'Leurre',
            '16000000-0000-0000-0000-0000000000c3')$$,
  'Carol crée une personne aidée avec l''id du profil d''Antoine'
);
select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '16000000-0000-0000-0000-0000000000a1/%'),
  0,
  'Carol ne lit pas la photo d''Antoine par cette personne aidée'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '16000000-0000-0000-0000-0000000000a1/autre.jpg')$$,
  '42501', null,
  'Carol n''écrit pas dans le dossier de la photo d''Antoine'
);

select * from finish();
rollback;
