-- Tests pgTAP de la migration 20261206120000_activity_import_schema.sql.
-- La base accueille les activités et structures importées d'un fichier source :
-- types de structure élargis, identifiant externe, places facultatives, tarif,
-- position et lien d'inscription. Rien de tout ça ne s'écrit depuis l'app.
-- Lancer : npx supabase test db
begin;
select plan(23);

insert into auth.users (id, email, raw_user_meta_data) values
  ('19000000-0000-0000-0000-0000000000a1', 'alice-import@example.test', '{"display_name":"Alice"}'),
  ('19000000-0000-0000-0000-0000000000b2', 'bob-import@example.test', '{"display_name":"Bob"}');

-- 1. Types de structure : les nouveaux passent, un inconnu reste refusé.
select lives_ok(
  $$insert into public.organizations (id, name, type, address, external_id)
    values ('29000000-0000-0000-0000-000000000001', 'Office de tourisme du Val', 'office_tourisme',
            '1 place de la Mairie, 05400 Veynes', 'AGENDA-test-val')$$,
  'une structure de type office_tourisme est acceptée'
);

select throws_ok(
  $$insert into public.organizations (name, type, address)
    values ('Simone', 'simone', '1 rue Test, Lille')$$,
  '23514',
  null,
  'un type de structure inconnu reste refusé'
);

-- 2. create_organization ne sert qu'aux quatre types d'origine : les autres
--    ne naissent que de l'import.
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$select public.create_organization('Office bidon', 'office_tourisme', '2 rue Test, Lille')$$,
  '22023',
  null,
  'un compte ne crée pas une structure de type office_tourisme'
);

select lives_ok(
  $$select public.create_organization('Club des Tilleuls', 'association', '3 rue Test, Lille')$$,
  'un compte crée toujours une association'
);

-- Le personnel ne change pas non plus le type de sa structure vers un type importé.
select throws_ok(
  $$update public.organizations set type = 'office_tourisme'
    where id = (select organization_id from public.organization_staff
                where profile_id = '19000000-0000-0000-0000-0000000000a1')$$,
  '42501',
  null,
  'le personnel ne change pas le type de sa structure en office_tourisme'
);

-- 3. Personnel : Alice publie une activité sans places ni identifiant externe.
select lives_ok(
  $$insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme)
    select '39000000-0000-0000-0000-000000000001', organization_id, 'Thé dansant',
           '2027-02-10 15:00:00+01', '2027-02-10 17:00:00+01', 'Salle des fêtes', null, 'Culture et spectacle'
    from public.organization_staff
    where profile_id = '19000000-0000-0000-0000-0000000000a1'$$,
  'le personnel publie une activité sans places (capacity vide)'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme)
    select organization_id, 'Zéro place', '2027-02-10 15:00:00+01', '2027-02-10 17:00:00+01', 'Salle', 0, 'Sport'
    from public.organization_staff
    where profile_id = '19000000-0000-0000-0000-0000000000a1'$$,
  '23514',
  null,
  'zéro place reste refusé : vide, oui ; zéro, non'
);

-- 4. Le personnel ne pose ni ne change l'identifiant externe ni les champs d'import.
select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme, external_id)
    select organization_id, 'Faux import', '2027-02-10 15:00:00+01', '2027-02-10 17:00:00+01', 'Salle', 10, 'Sport', 'OA-faux'
    from public.organization_staff
    where profile_id = '19000000-0000-0000-0000-0000000000a1'$$,
  '42501',
  null,
  'le personnel ne pose pas external_id à la création'
);

select throws_ok(
  $$update public.activities set external_id = 'OA-vole'
    where id = '39000000-0000-0000-0000-000000000001'$$,
  '42501',
  null,
  'le personnel ne change pas external_id'
);

select throws_ok(
  $$update public.activities set registration_url = 'https://exemple.test/inscription'
    where id = '39000000-0000-0000-0000-000000000001'$$,
  '42501',
  null,
  'le personnel ne change pas le lien d''inscription importé'
);

-- Le personnel garde la main sur le nom et l'adresse de sa structure.
-- Le type n'est plus modifiable depuis #83 (couvert dans schema_hardening_after_38.test.sql).
select lives_ok(
  $$update public.organizations set name = 'Club des Tilleuls 2', address = '4 rue Test, Lille'
    where id = (select organization_id from public.organization_staff
                where profile_id = '19000000-0000-0000-0000-0000000000a1')$$,
  'le personnel modifie le nom et l''adresse de sa structure'
);

-- Il ne pose pas non plus un identifiant externe sur sa propre structure.
select throws_ok(
  $$update public.organizations set external_id = 'AGENDA-pris'
    where id = (select organization_id from public.organization_staff
                where profile_id = '19000000-0000-0000-0000-0000000000a1')$$,
  '42501',
  null,
  'le personnel ne change pas l''identifiant externe de sa structure'
);

-- Il ne pose aucun champ d'import à la création d'une activité.
select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme, price_type)
    select organization_id, 'Faux tarif', '2027-02-10 15:00:00+01', '2027-02-10 17:00:00+01', 'Salle', 10, 'Sport', 'payant'
    from public.organization_staff
    where profile_id = '19000000-0000-0000-0000-0000000000a1'$$,
  '42501',
  null,
  'le personnel ne pose pas le tarif à la création'
);

-- Bob, sans structure, n'écrit rien non plus.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$update public.organizations set external_id = 'AGENDA-pris'
    where id = '29000000-0000-0000-0000-000000000001'$$,
  '42501',
  null,
  'un compte sans structure ne change pas l''identifiant externe d''une structure'
);

reset role;

-- 5. Unicité de l'identifiant externe : c'est elle qui rend l'import rejouable.
select throws_ok(
  $$insert into public.organizations (name, type, address, external_id)
    values ('Office bis', 'office_tourisme', '2 place de la Mairie, Veynes', 'AGENDA-test-val')$$,
  '23505',
  null,
  'deux structures ne partagent pas un identifiant externe'
);

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme, external_id)
values ('39000000-0000-0000-0000-000000000002', '29000000-0000-0000-0000-000000000001', 'Marché de Noël',
        '2026-12-19 09:00:00+01', '2026-12-19 18:00:00+01', 'Place du marché', null, 'Sortie et voyage', 'OA-test-noel');

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, capacity, theme, external_id)
    values ('29000000-0000-0000-0000-000000000001', 'Marché bis', '2026-12-19 09:00:00+01',
            '2026-12-19 18:00:00+01', 'Place du marché', null, 'Sortie et voyage', 'OA-test-noel')$$,
  '23505',
  null,
  'deux activités ne partagent pas un identifiant externe'
);

-- 6. Les champs d'import acceptent des valeurs justes et refusent le reste.
select lives_ok(
  $$update public.activities
    set price_type = 'payant', price_eur = 12.5, latitude = 44.53, longitude = 5.82,
        registration_url = 'https://exemple.test/inscription', source_url = 'https://exemple.test/agenda/noel'
    where id = '39000000-0000-0000-0000-000000000002'$$,
  'tarif, position et liens se posent en superutilisateur (l''import)'
);

select throws_ok(
  $$update public.activities set price_type = 'offert' where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'un type de tarif inconnu est refusé'
);

select throws_ok(
  $$update public.activities set price_eur = -1 where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'un prix négatif est refusé'
);

select throws_ok(
  $$update public.activities set latitude = 91 where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'une latitude hors de -90 à 90 est refusée'
);

select throws_ok(
  $$update public.activities set longitude = -181 where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'une longitude hors de -180 à 180 est refusée'
);

-- Un lien qui ne commence pas par http(s) n'est jamais ouvert par l'app.
select throws_ok(
  $$update public.activities set registration_url = 'javascript:alert(1)'
    where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'un lien d''inscription hors http(s) est refusé'
);

select throws_ok(
  $$update public.activities set source_url = 'ftp://exemple.test/agenda'
    where id = '39000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'un lien source hors http(s) est refusé'
);

select * from finish();
rollback;
