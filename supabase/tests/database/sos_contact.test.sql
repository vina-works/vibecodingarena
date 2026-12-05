-- Tests pgTAP du numéro SOS (migration 20261205230000_sos_contact.sql, #111) :
-- le compte Aîné lit le nom et le téléphone de son aidant principal par
-- my_sos_contact(), seulement si celui-ci a choisi de le partager. Personne
-- d'autre ne l'obtient, et phone reste illisible en direct.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(26);

-- Paula, aidante principale d'Éliane ; Marc, membre du cercle ; Oscar, aidant
-- principal de Gaston ; Éliane, le compte Aîné ; Gaston, le compte Aîné de la
-- fiche d'Oscar.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'paula-sos@example.test', '{"display_name":"Paula"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'marc-sos@example.test', '{"display_name":"Marc"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'oscar-sos@example.test', '{"display_name":"Oscar"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'eliane-sos@example.test', '{"display_name":"Eliane"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'gaston-sos@example.test', '{"display_name":"Gaston"}');

-- En superutilisateur : les fiches, les cercles, les liens des comptes Aîné et
-- les numéros (fictifs), tous non partagés au départ.
insert into public.care_recipients (id, full_name, created_by, account_id) values
  ('46000000-0000-0000-0000-000000000001', 'Éliane', '16000000-0000-0000-0000-0000000000a1', '16000000-0000-0000-0000-0000000000d4'),
  ('46000000-0000-0000-0000-000000000002', 'Gaston', '16000000-0000-0000-0000-0000000000c3', '16000000-0000-0000-0000-0000000000e5');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000c3', 'principal', now());

update public.profiles set phone = '0600000001' where id = '16000000-0000-0000-0000-0000000000a1';
update public.profiles set phone = '0600000002' where id = '16000000-0000-0000-0000-0000000000b2';
update public.profiles set phone = '0600000003' where id = '16000000-0000-0000-0000-0000000000c3';

-- 1. Le schéma et les droits de colonne.
select has_column(
  'public', 'profiles', 'phone_shared_with_elder',
  'profiles a une colonne phone_shared_with_elder'
);

select col_not_null(
  'public', 'profiles', 'phone_shared_with_elder',
  'phone_shared_with_elder n''est jamais null'
);

select col_default_is(
  'public', 'profiles', 'phone_shared_with_elder', 'false',
  'Le numéro n''est pas partagé par défaut'
);

select ok(
  has_column_privilege('authenticated', 'public.profiles', 'phone_shared_with_elder', 'UPDATE'),
  'Un compte connecté peut choisir de partager son numéro'
);

select ok(
  has_column_privilege('authenticated', 'public.profiles', 'phone_shared_with_elder', 'SELECT'),
  'Un compte connecté relit son choix de partage'
);

select ok(
  not has_column_privilege('authenticated', 'public.profiles', 'phone', 'SELECT'),
  'phone reste illisible en direct'
);

-- 2. Un visiteur anonyme n'appelle pas la fonction.
set local role anon;
select throws_ok(
  $$select * from public.my_sos_contact()$$,
  '42501', null,
  'anon n''appelle pas my_sos_contact()'
);

-- 3. Éliane, compte Aîné : rien tant que Paula n'a pas partagé.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Sans partage, Éliane n''obtient aucun numéro'
);

-- 4. Paula partage son numéro par l'API : elle modifie sa propre ligne.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$update public.profiles set phone_shared_with_elder = true
    where id = '16000000-0000-0000-0000-0000000000a1'$$,
  'Paula choisit de partager son numéro'
);

select is(
  (select phone_shared_with_elder from public.profiles where id = '16000000-0000-0000-0000-0000000000a1'),
  true,
  'Paula relit son choix de partage'
);

-- Paula ne partage pas le numéro de Marc à sa place.
update public.profiles set phone_shared_with_elder = true
  where id = '16000000-0000-0000-0000-0000000000b2';

-- L'aidant principal lui-même n'est pas un compte Aîné.
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Paula n''obtient aucun numéro par la fonction'
);

reset role;
select is(
  (select phone_shared_with_elder from public.profiles where id = '16000000-0000-0000-0000-0000000000b2'),
  false,
  'Le choix de Marc n''a pas changé'
);

-- 5. Éliane obtient maintenant le nom et le numéro de Paula, et seulement eux.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select results_eq(
  $$select name, phone from public.my_sos_contact()$$,
  $$values ('Paula'::text, '0600000001'::text)$$,
  'Éliane obtient le nom et le numéro de Paula'
);

-- 6. Les autres comptes n'obtiennent rien.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Marc, membre du cercle, n''obtient aucun numéro'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Oscar, d''un autre cercle, n''obtient aucun numéro'
);

-- Gaston, compte Aîné d'un autre cercle : Oscar n'a pas partagé, et Paula
-- n'est pas son aidante.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Gaston n''obtient pas le numéro de l''aidante d''Éliane'
);

-- 7. Le numéro d'un simple membre n'est jamais rendu, même partagé.
reset role;
update public.profiles set phone_shared_with_elder = true
  where id = '16000000-0000-0000-0000-0000000000b2';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select phone from public.my_sos_contact()$$,
  $$values ('0600000001'::text)$$,
  'Avec Marc partagé aussi, Éliane n''obtient que Paula'
);

reset role;
update public.profiles set phone_shared_with_elder = false
  where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Paula retire son partage : Éliane n''obtient plus rien, pas même Marc'
);

-- 8. Un numéro vide, même partagé, ne compte pas.
reset role;
update public.profiles set phone = '   ', phone_shared_with_elder = true
  where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Un numéro vide n''est pas rendu'
);

-- 9. Le nom : le nom complet s'il existe, sinon le pseudo.
reset role;
update public.profiles set phone = '0600000001', full_name = 'Paula Martin'
  where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select name from public.my_sos_contact()$$,
  $$values ('Paula Martin'::text)$$,
  'Le nom complet passe avant le pseudo'
);

-- 10. Un aidant principal qui n'a pas encore rejoint le cercle n'est pas rendu.
reset role;
-- Sans jeton, comme une migration : la garde des invitations ne s'applique pas.
select set_config('request.jwt.claims', '', true);
update public.circle_members set joined_at = null
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select * from public.my_sos_contact()$$,
  'Un aidant principal pas encore entré dans le cercle n''est pas rendu'
);

-- 11. La fonction ne s'écrit pas par-dessus : security definer et search_path figé.
reset role;
select is(
  (select prosecdef from pg_proc where oid = 'public.my_sos_contact()'::regprocedure),
  true,
  'my_sos_contact() est security definer'
);

select ok(
  (select proconfig @> array['search_path=""'] from pg_proc where oid = 'public.my_sos_contact()'::regprocedure),
  'my_sos_contact() fige son search_path'
);

select ok(
  has_function_privilege('authenticated', 'public.my_sos_contact()', 'EXECUTE'),
  'Un compte connecté appelle my_sos_contact()'
);

select ok(
  not has_function_privilege('anon', 'public.my_sos_contact()', 'EXECUTE'),
  'anon n''a pas le droit d''appeler my_sos_contact()'
);

select ok(
  not has_function_privilege('public', 'public.my_sos_contact()', 'EXECUTE'),
  'public n''a pas le droit d''appeler my_sos_contact()'
);

select * from finish();
rollback;
