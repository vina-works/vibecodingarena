-- Tests pgTAP de la migration 20261206210100_partner_reads_profile_photos.sql (#283).
-- Un membre d'une structure lit les portraits de ses collegues, des residents
-- rattaches a son EHPAD et des personnes aidees inscrites (hors refusee) a ses
-- activites. Il ne lit aucun portrait d'une autre structure ni d'une inscription
-- refusee, et n'a aucun droit d'ecriture dans leurs dossiers.
begin;
select plan(13);

-- Alice et Chloe : EHPAD des Ormes. Dave : Club des Saules.
-- Bob : aidant familial (sans structure).
insert into auth.users (id, email, raw_user_meta_data) values
  ('28300000-0000-0000-0000-0000000000a1', 'alice-283@example.test', '{"display_name":"Alice"}'),
  ('28300000-0000-0000-0000-0000000000c3', 'chloe-283@example.test', '{"display_name":"Chloe"}'),
  ('28300000-0000-0000-0000-0000000000d4', 'dave-283@example.test', '{"display_name":"Dave"}'),
  ('28300000-0000-0000-0000-0000000000b2', 'bob-283@example.test', '{"display_name":"Bob"}');

update public.profiles
set photo_path = id::text || '/photo.jpg'
where id in (
  '28300000-0000-0000-0000-0000000000a1',
  '28300000-0000-0000-0000-0000000000c3',
  '28300000-0000-0000-0000-0000000000d4'
);

insert into public.organizations (id, name, type, address) values
  ('28310000-0000-0000-0000-000000000001', 'EHPAD des Ormes', 'ehpad', '3 rue des Ormes, Lens'),
  ('28310000-0000-0000-0000-000000000002', 'Club des Saules', 'association', '2 rue des Saules, Lens');

insert into public.organization_staff (profile_id, organization_id) values
  ('28300000-0000-0000-0000-0000000000a1', '28310000-0000-0000-0000-000000000001'),
  ('28300000-0000-0000-0000-0000000000c3', '28310000-0000-0000-0000-000000000001'),
  ('28300000-0000-0000-0000-0000000000d4', '28310000-0000-0000-0000-000000000002');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('28320000-0000-0000-0000-000000000001', '28310000-0000-0000-0000-000000000001', 'Atelier chant',
   '2027-04-10 14:00:00+01', '2027-04-10 16:00:00+01', 'Salon', 15, 'Chant'),
  ('28320000-0000-0000-0000-000000000002', '28310000-0000-0000-0000-000000000002', 'Loto',
   '2027-04-12 15:00:00+01', '2027-04-12 17:00:00+01', 'Foyer', 20, 'Jeux');

-- Simone : residente de l'EHPAD d'Alice.
-- Lucien : inscrit (acceptee) a l'atelier chant d'Alice.
-- Rose : inscription refusee a l'atelier chant d'Alice.
-- Gaston : inscrit au loto de Dave uniquement.
insert into public.care_recipients (id, full_name, ehpad_id, created_by, photo_path) values
  ('28330000-0000-0000-0000-000000000001', 'Simone', '28310000-0000-0000-0000-000000000001',
   '28300000-0000-0000-0000-0000000000b2', '28330000-0000-0000-0000-000000000001/photo.jpg'),
  ('28330000-0000-0000-0000-000000000002', 'Lucien', null,
   '28300000-0000-0000-0000-0000000000b2', '28330000-0000-0000-0000-000000000002/photo.jpg'),
  ('28330000-0000-0000-0000-000000000003', 'Rose', null,
   '28300000-0000-0000-0000-0000000000b2', '28330000-0000-0000-0000-000000000003/photo.jpg'),
  ('28330000-0000-0000-0000-000000000004', 'Gaston', null,
   '28300000-0000-0000-0000-0000000000b2', '28330000-0000-0000-0000-000000000004/photo.jpg');

insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
  ('28320000-0000-0000-0000-000000000001', '28330000-0000-0000-0000-000000000002', '28300000-0000-0000-0000-0000000000b2', 'acceptee'),
  ('28320000-0000-0000-0000-000000000001', '28330000-0000-0000-0000-000000000003', '28300000-0000-0000-0000-0000000000b2', 'refusee'),
  ('28320000-0000-0000-0000-000000000002', '28330000-0000-0000-0000-000000000004', '28300000-0000-0000-0000-0000000000b2', 'proposee');

insert into storage.objects (bucket_id, name) values
  ('profile-photos', '28300000-0000-0000-0000-0000000000a1/photo.jpg'),
  ('profile-photos', '28300000-0000-0000-0000-0000000000c3/photo.jpg'),
  ('profile-photos', '28300000-0000-0000-0000-0000000000d4/photo.jpg'),
  ('profile-photos', '28330000-0000-0000-0000-000000000001/photo.jpg'),
  ('profile-photos', '28330000-0000-0000-0000-000000000002/photo.jpg'),
  ('profile-photos', '28330000-0000-0000-0000-000000000003/photo.jpg'),
  ('profile-photos', '28330000-0000-0000-0000-000000000004/photo.jpg');

-- 1. Anonyme refuse sur les deux RPC.
set local role anon;
select throws_ok(
  $$select * from public.list_organization_staff()$$,
  '42501', null,
  'anon n''appelle pas list_organization_staff'
);
select throws_ok(
  $$select * from public.registered_care_recipient_names()$$,
  '42501', null,
  'anon n''appelle pas registered_care_recipient_names'
);

-- 2. Alice (EHPAD des Ormes).
set local role authenticated;
set local request.jwt.claims = '{"sub":"28300000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28300000-0000-0000-0000-0000000000c3/%'),
  1,
  'Alice lit le portrait de sa collegue Chloe'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28300000-0000-0000-0000-0000000000d4/%'),
  0,
  'Alice ne lit pas le portrait de Dave (autre structure)'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28330000-0000-0000-0000-000000000001/%'),
  1,
  'Alice lit le portrait de Simone, residente de son EHPAD'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28330000-0000-0000-0000-000000000002/%'),
  1,
  'Alice lit le portrait de Lucien, inscrit a son activite'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28330000-0000-0000-0000-000000000003/%'),
  0,
  'Alice ne lit pas le portrait de Rose (inscription refusee)'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28330000-0000-0000-0000-000000000004/%'),
  0,
  'Alice ne lit pas le portrait de Gaston (inscrit chez Dave)'
);

select is(
  (select photo_path from public.list_organization_staff()
    where profile_id = '28300000-0000-0000-0000-0000000000c3'),
  '28300000-0000-0000-0000-0000000000c3/photo.jpg',
  'list_organization_staff renvoie le photo_path de la collegue Chloe'
);

select is(
  (select photo_path from public.registered_care_recipient_names('28320000-0000-0000-0000-000000000001')
    where care_recipient_id = '28330000-0000-0000-0000-000000000002'),
  '28330000-0000-0000-0000-000000000002/photo.jpg',
  'registered_care_recipient_names renvoie le photo_path de Lucien'
);

select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '28330000-0000-0000-0000-000000000001/autre.jpg')$$,
  '42501', null,
  'Alice ne peut pas ecrire dans le dossier photo d''une residente'
);

select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('profile-photos', '28300000-0000-0000-0000-0000000000c3/autre.jpg')$$,
  '42501', null,
  'Alice ne peut pas ecrire dans le dossier photo de sa collegue'
);

-- 3. Dave (Club des Saules) ne lit pas la residente de l'EHPAD d'Alice.
set local request.jwt.claims = '{"sub":"28300000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '28330000-0000-0000-0000-000000000001/%'),
  0,
  'Dave ne lit pas le portrait de Simone (residente d''un autre EHPAD)'
);

select * from finish();
rollback;
