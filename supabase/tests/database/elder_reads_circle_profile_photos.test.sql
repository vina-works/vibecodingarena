-- Tests pgTAP : le compte Aine lit les portraits des membres de son cercle (#278).
-- Robert, personne aidee liee a un compte Aine, doit pouvoir lire les portraits
-- des membres ayant rejoint son cercle (Antoine et Kate), mais pas les invites
-- en attente (Eve), ni les personnes hors du cercle (Carol). Il lit aussi la
-- photo de sa propre fiche.
begin;
select plan(6);

insert into auth.users (id, email, raw_user_meta_data) values
  ('27800000-0000-0000-0000-0000000000a1', 'antoine-278@example.test', '{"display_name":"Antoine"}'),
  ('27800000-0000-0000-0000-0000000000b2', 'kate-278@example.test', '{"display_name":"Kate"}'),
  ('27800000-0000-0000-0000-0000000000c3', 'eve-278@example.test', '{"display_name":"Eve"}'),
  ('27800000-0000-0000-0000-0000000000d4', 'carol-278@example.test', '{"display_name":"Carol"}'),
  ('27800000-0000-0000-0000-0000000000e5', 'robert-278@example.test', '{"display_name":"Robert"}');

insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('27800000-0000-0000-0000-000000000001', 'Robert', '27800000-0000-0000-0000-0000000000a1',
   '27800000-0000-0000-0000-0000000000e5');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('27800000-0000-0000-0000-000000000001', '27800000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('27800000-0000-0000-0000-000000000001', '27800000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('27800000-0000-0000-0000-000000000001', '27800000-0000-0000-0000-0000000000c3', 'membre', null);

insert into storage.objects (bucket_id, name) values
  ('profile-photos', '27800000-0000-0000-0000-0000000000a1/photo.jpg'),
  ('profile-photos', '27800000-0000-0000-0000-0000000000b2/photo.jpg'),
  ('profile-photos', '27800000-0000-0000-0000-0000000000c3/photo.jpg'),
  ('profile-photos', '27800000-0000-0000-0000-0000000000d4/photo.jpg'),
  ('profile-photos', '27800000-0000-0000-0000-000000000001/photo.jpg');

set local role authenticated;
set local request.jwt.claims = '{"sub":"27800000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '27800000-0000-0000-0000-0000000000a1/%'),
  1,
  'Robert lit le portrait d''Antoine, membre principal du cercle'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '27800000-0000-0000-0000-0000000000b2/%'),
  1,
  'Robert lit le portrait de Kate, membre ayant rejoint le cercle'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '27800000-0000-0000-0000-0000000000c3/%'),
  0,
  'Robert ne lit pas le portrait d''Eve, invitee en attente'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '27800000-0000-0000-0000-0000000000d4/%'),
  0,
  'Robert ne lit pas le portrait de Carol, hors du cercle'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'
      and name like '27800000-0000-0000-0000-000000000001/%'),
  1,
  'Robert lit la photo de sa propre fiche'
);

select is(
  (select count(*)::int from storage.objects
    where bucket_id = 'profile-photos'),
  3,
  'Robert ne voit exactement que ces trois photos'
);

select * from finish();
rollback;
