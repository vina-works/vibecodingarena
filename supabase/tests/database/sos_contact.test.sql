-- Tests pgTAP du numéro SOS (migration 20261206110000_sos_contact.sql, #111) :
-- le compte Aîné lit le nom et le téléphone de son aidant principal par
-- my_sos_contact(), seulement si celui-ci a choisi de le partager dans ce
-- cercle. Personne d'autre ne l'obtient, personne ne coche le choix d'un autre,
-- et phone reste illisible en direct.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(35);

-- Paula, aidante principale d'Éliane ; Marc, membre du cercle ; Oscar, aidant
-- principal de Gaston ; Éliane et Gaston, leurs comptes Aîné ; Nina, une
-- seconde aidante principale d'Éliane, ajoutée plus bas.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'paula-sos@example.test', '{"display_name":"Paula"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'marc-sos@example.test', '{"display_name":"Marc"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'oscar-sos@example.test', '{"display_name":"Oscar"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'eliane-sos@example.test', '{"display_name":"Eliane"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'gaston-sos@example.test', '{"display_name":"Gaston"}'),
  ('16000000-0000-0000-0000-0000000000f6', 'nina-sos@example.test', '{"display_name":"Nina"}');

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
update public.profiles set phone = '0600000006' where id = '16000000-0000-0000-0000-0000000000f6';

-- 1. Le schéma et les droits de colonne.
select has_column(
  'public', 'circle_members', 'phone_shared_with_elder',
  'circle_members a une colonne phone_shared_with_elder'
);

select col_not_null(
  'public', 'circle_members', 'phone_shared_with_elder',
  'phone_shared_with_elder n''est jamais null'
);

select col_default_is(
  'public', 'circle_members', 'phone_shared_with_elder', 'false',
  'Le numéro n''est pas partagé par défaut'
);

select ok(
  has_column_privilege('authenticated', 'public.circle_members', 'phone_shared_with_elder', 'UPDATE'),
  'Un compte connecté peut modifier son choix de partage'
);

select ok(
  not has_column_privilege('authenticated', 'public.profiles', 'phone', 'SELECT'),
  'phone reste illisible en direct'
);

-- 2. Un visiteur anonyme n'appelle pas la fonction.
set local role anon;
select throws_ok(
  $$select 1 from public.my_sos_contact()$$,
  '42501', null,
  'anon n''appelle pas my_sos_contact()'
);

-- 3. Éliane, compte Aîné : rien tant que Paula n'a pas partagé.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Sans partage, Éliane n''obtient aucun numéro'
);

-- 4. Paula partage son numéro dans le cercle d'Éliane, par l'API.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok(
  $$update public.circle_members set phone_shared_with_elder = true
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'
      and profile_id = '16000000-0000-0000-0000-0000000000a1'$$,
  'Paula choisit de partager son numéro dans le cercle d''Éliane'
);

select is(
  (select phone_shared_with_elder from public.circle_members
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'
      and profile_id = '16000000-0000-0000-0000-0000000000a1'),
  true,
  'Paula relit son choix de partage'
);

select throws_ok(
  $$update public.circle_members set phone_shared_with_elder = true
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'
      and profile_id = '16000000-0000-0000-0000-0000000000b2'$$,
  '42501', null,
  'Paula, aidante principale, ne partage pas le numéro de Marc à sa place'
);

select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Paula, qui n''est pas un compte Aîné, n''obtient aucun numéro'
);

-- 5. Éliane obtient maintenant le nom et le numéro de Paula, et seulement eux.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select results_eq(
  $$select name, phone from public.my_sos_contact()$$,
  $$values ('Paula'::text, '0600000001'::text)$$,
  'Éliane obtient le nom et le numéro de Paula'
);

-- 6. Les autres comptes n'obtiennent rien.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Marc, membre du cercle, n''obtient aucun numéro'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Gaston n''obtient pas le numéro de l''aidante d''Éliane'
);

-- 7. Le numéro d'un simple membre n'est jamais rendu, même partagé.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok(
  $$update public.circle_members set phone_shared_with_elder = true
    where care_recipient_id = '46000000-0000-0000-0000-000000000001'
      and profile_id = '16000000-0000-0000-0000-0000000000b2'$$,
  'Marc partage son propre numéro'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select phone from public.my_sos_contact()$$,
  $$values ('0600000001'::text)$$,
  'Avec Marc partagé aussi, Éliane n''obtient que Paula'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
update public.circle_members set phone_shared_with_elder = false
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000a1';

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Paula retire son partage : Éliane n''obtient plus rien, pas même Marc'
);

-- 8. Le choix vaut pour un cercle. Oscar, aidant principal de Gaston, invite
--    Paula par un lien (#158 : plus de ligne en attente), puis la passe
--    principale : son choix dans le cercle d'Éliane ne s'étend pas à celui de
--    Gaston.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
update public.circle_members set phone_shared_with_elder = true
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000a1';

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, phone_shared_with_elder)
    values ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000a1', 'membre', true)$$,
  '42501', null,
  'Oscar n''invite pas Paula avec le partage déjà coché'
);

select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000a1', 'membre')$$,
  '42501', null,
  'Oscar ne crée plus de ligne en attente pour Paula'
);

-- Le lien d'Oscar, posé en superutilisateur avec un jeton connu.
reset role;
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by) values
  ('46000000-0000-0000-0000-000000000002', 'paula-sos@example.test',
   sha256(convert_to('tok-sos-paula', 'UTF8')), '16000000-0000-0000-0000-0000000000c3');
set local role authenticated;

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select status from public.accept_circle_invitation('tok-sos-paula')),
  'joined',
  'Paula rejoint le cercle de Gaston par le lien'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select lives_ok(
  $$update public.circle_members set role = 'principal'
    where care_recipient_id = '46000000-0000-0000-0000-000000000002'
      and profile_id = '16000000-0000-0000-0000-0000000000a1'$$,
  'Oscar passe Paula aidante principale de Gaston'
);

select throws_ok(
  $$update public.circle_members set phone_shared_with_elder = true
    where care_recipient_id = '46000000-0000-0000-0000-000000000002'
      and profile_id = '16000000-0000-0000-0000-0000000000a1'$$,
  '42501', null,
  'Oscar ne coche pas le partage de Paula dans son cercle'
);

-- Depuis #158, la politique circle_members_insert refuse déjà la ligne proposée
-- avant le conflit ; le garde du partage tient l'update direct, testé au-dessus.
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000a1', 'membre')
    on conflict (care_recipient_id, profile_id) do update set phone_shared_with_elder = true$$,
  '42501', null,
  'Oscar ne coche pas le partage de Paula par un upsert'
);

select throws_ok(
  $$with gone as (
      delete from public.circle_members
       where care_recipient_id = '46000000-0000-0000-0000-000000000002'
         and profile_id = '16000000-0000-0000-0000-0000000000a1'
       returning care_recipient_id, profile_id, role
    )
    insert into public.circle_members (care_recipient_id, profile_id, role, phone_shared_with_elder)
    select care_recipient_id, profile_id, role, true from gone$$,
  '42501', null,
  'Oscar ne supprime pas Paula pour la réinsérer déjà cochée'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Gaston n''obtient pas le numéro de Paula, partagé pour Éliane seulement'
);

-- 9. Un numéro vide, même partagé, ne compte pas.
reset role;
set local request.jwt.claims = '';
update public.profiles set phone = '   ' where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Un numéro vide n''est pas rendu'
);

-- 10. Le nom : le nom complet s'il existe, sinon le pseudo.
reset role;
set local request.jwt.claims = '';
update public.profiles set phone = '0600000001', full_name = 'Paula Martin'
  where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select name from public.my_sos_contact()$$,
  $$values ('Paula Martin'::text)$$,
  'Le nom complet passe avant le pseudo'
);

reset role;
set local request.jwt.claims = '';
update public.profiles set full_name = '   ' where id = '16000000-0000-0000-0000-0000000000a1';

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select name from public.my_sos_contact()$$,
  $$values ('Paula'::text)$$,
  'Un nom complet vide laisse la place au pseudo'
);

-- 11. Deux aidantes principales qui partagent : celle entrée la première.
--     Nina, entrée la veille, passe avant Paula.
reset role;
set local request.jwt.claims = '';
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at, phone_shared_with_elder) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000f6', 'principal', now() - interval '1 day', true);

set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select results_eq(
  $$select name, phone from public.my_sos_contact()$$,
  $$values ('Nina'::text, '0600000006'::text)$$,
  'Entre deux aidantes principales, Éliane obtient la première entrée'
);

-- 12. Une aidante principale pas encore entrée dans le cercle n'est pas rendue.
reset role;
set local request.jwt.claims = '';
update public.circle_members set joined_at = null
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000f6';

-- Paula décoche : Nina, qui partage, est la seule candidate.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
update public.circle_members set phone_shared_with_elder = false
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000a1';

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select name, phone from public.my_sos_contact()$$,
  'Nina, qui partage mais n''est pas encore entrée, n''est pas rendue'
);

-- 13. Les droits sur la fonction.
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

select finish();
rollback;
