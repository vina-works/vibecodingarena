-- Tests pgTAP de la ville du proche (migration
-- 20261205233000_care_recipient_city.sql, #28) : le cercle saisit et modifie
-- care_recipients.city, de 2 à 100 caractères ou vide ; un compte hors du
-- cercle ne la change pas.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(29);

-- Paula, aidante principale de Rose ; Marc, membre du cercle ; Oscar, compte
-- extérieur ; Rose, le compte Aîné lié ; Erin, personnel de l'EHPAD de Rose.
insert into auth.users (id, email, raw_user_meta_data) values
  ('28000000-0000-0000-0000-0000000000a1', 'paula-ville@example.test', '{"display_name":"Paula"}'),
  ('28000000-0000-0000-0000-0000000000b2', 'marc-ville@example.test', '{"display_name":"Marc"}'),
  ('28000000-0000-0000-0000-0000000000c3', 'oscar-ville@example.test', '{"display_name":"Oscar"}'),
  ('28000000-0000-0000-0000-0000000000d4', 'rose-ville@example.test', '{"display_name":"Rose"}'),
  ('28000000-0000-0000-0000-0000000000e5', 'erin-ville@example.test', '{"display_name":"Erin"}');

-- En superutilisateur : l'EHPAD d'Erin, la fiche de Rose, sans ville, liée à
-- son compte, et son cercle.
insert into public.organizations (id, name, type, address) values
  ('28000000-0000-0000-0001-000000000001', 'EHPAD des Tilleuls', 'ehpad', '5 rue des Tilleuls, Douai');
insert into public.organization_staff (profile_id, organization_id) values
  ('28000000-0000-0000-0000-0000000000e5', '28000000-0000-0000-0001-000000000001');

insert into public.care_recipients (id, full_name, ehpad_id, created_by, account_id) values
  ('28000000-0000-0000-0004-000000000001', 'Rose', '28000000-0000-0000-0001-000000000001',
   '28000000-0000-0000-0000-0000000000a1', '28000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('28000000-0000-0000-0004-000000000001', '28000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('28000000-0000-0000-0004-000000000001', '28000000-0000-0000-0000-0000000000b2', 'membre', now());

-- 1. Le schéma et les droits de colonne.
select has_column('public', 'care_recipients', 'city', 'care_recipients a une colonne city');
select col_type_is('public', 'care_recipients', 'city', 'text', 'city est du texte');
select col_is_null('public', 'care_recipients', 'city', 'city est facultative');

select ok(
  has_column_privilege('authenticated', 'public.care_recipients', 'city', 'INSERT'),
  'Un compte connecté a le droit d''insérer city'
);

select ok(
  has_column_privilege('authenticated', 'public.care_recipients', 'city', 'UPDATE'),
  'Un compte connecté a le droit de modifier city'
);

select ok(
  not has_column_privilege('authenticated', 'public.care_recipients', 'account_id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.care_recipients', 'account_id', 'UPDATE'),
  'account_id reste hors d''atteinte d''un compte connecté'
);

select ok(
  not has_column_privilege('anon', 'public.care_recipients', 'city', 'UPDATE'),
  'Un visiteur anonyme n''a pas le droit de modifier city'
);

-- 2. Paula, aidante principale : elle crée un proche avec sa ville.
set local role authenticated;
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$insert into public.care_recipients (id, full_name, created_by, city)
    values ('28000000-0000-0000-0004-000000000002', 'Hugo', '28000000-0000-0000-0000-0000000000a1', 'Arras')$$,
  'Paula crée une personne aidée avec sa ville'
);

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000002'),
  'Arras',
  'La ville de Hugo est enregistrée'
);

select lives_ok(
  $$update public.care_recipients set city = 'Douai'
    where id = '28000000-0000-0000-0004-000000000001'$$,
  'Paula saisit la ville de Rose'
);

-- 3. Marc, membre du cercle sans l'avoir créé : il modifie et efface la ville.
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Douai',
  'Marc lit la ville saisie par Paula'
);

select lives_ok(
  $$update public.care_recipients set city = 'Lens'
    where id = '28000000-0000-0000-0004-000000000001'$$,
  'Marc modifie la ville de Rose'
);

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'La ville de Rose est celle de Marc'
);

select lives_ok(
  $$update public.care_recipients set city = null
    where id = '28000000-0000-0000-0004-000000000001'$$,
  'Marc efface la ville de Rose'
);

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  null,
  'Rose n''a plus de ville'
);

select throws_ok(
  $$update public.care_recipients set city = 'L'
    where id = '28000000-0000-0000-0004-000000000001'$$,
  '23514', null,
  'Une ville d''un caractère est refusée'
);

select throws_ok(
  $$update public.care_recipients set city = repeat('a', 101)
    where id = '28000000-0000-0000-0004-000000000001'$$,
  '23514', null,
  'Une ville de plus de 100 caractères est refusée'
);

select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, city)
    values ('Irène', '28000000-0000-0000-0000-0000000000b2', 'L')$$,
  '23514', null,
  'Une ville d''un caractère est refusée à la création'
);

select lives_ok(
  $$update public.care_recipients set city = repeat('é', 100)
    where id = '28000000-0000-0000-0004-000000000001'$$,
  'Une ville de 100 caractères, accents compris, est acceptée'
);

select lives_ok(
  $$update public.care_recipients set city = 'Lens'
    where id = '28000000-0000-0000-0004-000000000001'$$,
  'Marc remet la ville de Rose'
);

-- 4. Oscar, compte extérieur. La politique d'update lui cache la fiche :
--    l'update ne touche aucune ligne, sans erreur. La ville est relue en
--    superutilisateur après chaque tentative.
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
update public.care_recipients set city = 'Paris'
  where id = '28000000-0000-0000-0004-000000000001';

reset role;
select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'Oscar ne change pas la ville de Rose'
);

-- 5. Rose, compte Aîné lié : elle lit sa ville, sans la changer.
set local role authenticated;
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'Rose lit sa propre ville'
);

update public.care_recipients set city = 'Paris'
  where id = '28000000-0000-0000-0004-000000000001';

reset role;
select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'Rose ne change pas sa ville : elle n''est pas dans le cercle'
);

-- 6. Erin, personnel de l'EHPAD : elle lit la fiche de sa résidente, sans
--    changer la ville.
set local role authenticated;
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  1,
  'Erin lit la fiche de Rose, sa résidente'
);

update public.care_recipients set city = 'Paris'
  where id = '28000000-0000-0000-0004-000000000001';

reset role;
select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'Erin ne change pas la ville de Rose'
);

-- 7. Oscar ne crée pas non plus une fiche au nom de Paula, ville comprise.
set local role authenticated;
set local request.jwt.claims = '{"sub":"28000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select throws_ok(
  $$insert into public.care_recipients (full_name, created_by, city)
    values ('Jules', '28000000-0000-0000-0000-0000000000a1', 'Paris')$$,
  '42501', null,
  'Oscar ne crée pas une fiche au nom de Paula'
);

-- 8. Un visiteur anonyme ne modifie rien.
set local role anon;

select throws_ok(
  $$update public.care_recipients set city = 'Paris'
    where id = '28000000-0000-0000-0004-000000000001'$$,
  '42501', null,
  'anon ne modifie pas la ville'
);

-- 9. Après ces tentatives, en superutilisateur.
reset role;

select is(
  (select city from public.care_recipients where id = '28000000-0000-0000-0004-000000000001'),
  'Lens',
  'La ville de Rose est toujours celle de Marc'
);

select is(
  (select count(*)::int from public.care_recipients
   where created_by in ('28000000-0000-0000-0000-0000000000b2', '28000000-0000-0000-0000-0000000000c3')),
  0,
  'Ni Marc ni Oscar n''ont créé de fiche'
);

select * from finish();
rollback;
