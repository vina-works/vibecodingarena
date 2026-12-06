-- Tests pgTAP du type d'activité `visite` (#36, AIN-06) : une visite est une
-- activité, proposée à la personne aidée par un membre de son cercle ou par la
-- structure qui l'héberge.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(59);

-- Bob, aidant principal de Lucien ; Carl, membre du cercle de Marthe et, en plus,
-- membre du cercle de Lucien ; Dora, aidante principale de Marthe ; Alice,
-- personnel de l'EHPAD d'où Marthe est résidente ; Eve, personnel d'un autre EHPAD ;
-- Gina, seconde personne du personnel de l'EHPAD d'Alice ; Fred, un compte sans
-- lien ; Lucien, le compte Aîné de Lucien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'alice-visite@example.test', '{"display_name":"Alice"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'bob-visite@example.test', '{"display_name":"Bob"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'carl-visite@example.test', '{"display_name":"Carl"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'dora-visite@example.test', '{"display_name":"Dora"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'eve-visite@example.test', '{"display_name":"Eve"}'),
  ('16000000-0000-0000-0000-0000000000f6', 'fred-visite@example.test', '{"display_name":"Fred"}'),
  ('16000000-0000-0000-0000-0000000000a7', 'lucien-visite@example.test', '{"display_name":"Lucien"}'),
  ('16000000-0000-0000-0000-0000000000a8', 'gina-visite@example.test', '{"display_name":"Gina"}'),
  ('16000000-0000-0000-0000-0000000000a9', 'hugo.durand-visite@example.test', '{}'),
  ('16000000-0000-0000-0000-0000000000aa', 'ines-visite@example.test', '{}');

-- Hugo n'a ni pseudo ni nom complet ; Ines n'a qu'un nom complet, précédé
-- d'espaces, et un pseudo fait d'espaces (la base l'accepte).
update public.profiles set full_name = '  Ines Martin', display_name = '   '
  where id = '16000000-0000-0000-0000-0000000000aa';

insert into public.organizations (id, name, type, address) values
  ('26000000-0000-0000-0000-000000000001', 'EHPAD des Tilleuls', 'ehpad', '4 rue des Tilleuls, Lille'),
  ('26000000-0000-0000-0000-000000000002', 'EHPAD des Cèdres', 'ehpad', '9 rue des Cèdres, Lille');

insert into public.organization_staff (profile_id, organization_id) values
  ('16000000-0000-0000-0000-0000000000a1', '26000000-0000-0000-0000-000000000001'),
  ('16000000-0000-0000-0000-0000000000a8', '26000000-0000-0000-0000-000000000001'),
  ('16000000-0000-0000-0000-0000000000e5', '26000000-0000-0000-0000-000000000002');

insert into public.care_recipients (id, full_name, created_by, ehpad_id, account_id) values
  ('46000000-0000-0000-0000-000000000001', 'Lucien', '16000000-0000-0000-0000-0000000000b2', null,
   '16000000-0000-0000-0000-0000000000a7'),
  ('46000000-0000-0000-0000-000000000002', 'Marthe', '16000000-0000-0000-0000-0000000000d4',
   '26000000-0000-0000-0000-000000000001', null);

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'principal', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000c3', 'membre', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a9', 'membre', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000aa', 'membre', now()),
  ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000d4', 'principal', now()),
  ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000c3', 'membre', now());

-- Une activité ordinaire de la structure d'Alice, lisible par tous les comptes.
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', 'Atelier chant',
   now() + interval '3 days', now() + interval '3 days 2 hours', 'Salon', 12, 'Musique');

-- Les visites créées plus bas, retrouvées par comptes.
create temp table visit_ids (label text primary key, activity_id uuid);
grant all on visit_ids to authenticated, anon;

-- 1. Les colonnes et la contrainte de forme.
select has_column('public', 'activities', 'type', 'activities a une colonne type');
select has_column('public', 'activities', 'care_recipient_id', 'activities a une colonne care_recipient_id');
select has_column('public', 'activities', 'created_by', 'activities a une colonne created_by');

select is(
  (select type from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  'activite',
  'une activité existante est de type activite'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, theme, type, created_by)
    values ('26000000-0000-0000-0000-000000000001', 'Visite sans proche', now() + interval '1 day',
            now() + interval '1 day 1 hour', 'Chambre', 'Visite', 'visite',
            '16000000-0000-0000-0000-0000000000b2')$$,
  '23514', null,
  'une visite sans personne aidée est refusée par la base'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, theme, type)
    values (null, 'Atelier sans structure', now() + interval '1 day', now() + interval '1 day 1 hour',
            'Salon', 'Musique', 'activite')$$,
  '23514', null,
  'une activité ordinaire sans structure est refusée par la base'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, theme, type)
    values ('26000000-0000-0000-0000-000000000001', 'Atelier sans lieu', now() + interval '1 day',
            now() + interval '1 day 1 hour', 'Musique', 'activite')$$,
  '23514', null,
  'une activité ordinaire sans lieu est refusée par la base'
);

select throws_ok(
  $$insert into public.activities (organization_id, title, starts_at, ends_at, location, theme, type, care_recipient_id)
    values ('26000000-0000-0000-0000-000000000001', 'Atelier visé', now() + interval '1 day',
            now() + interval '1 day 1 hour', 'Salon', 'Musique', 'activite',
            '46000000-0000-0000-0000-000000000001')$$,
  '23514', null,
  'une activité ordinaire ne vise aucune personne aidée'
);

select throws_ok(
  $$insert into public.activities (title, starts_at, ends_at, theme, type, care_recipient_id, created_by)
    values ('Visite sans thème fixé', now() + interval '1 day', now() + interval '1 day 1 hour',
            'Musique', 'visite', '46000000-0000-0000-0000-000000000001',
            '16000000-0000-0000-0000-0000000000b2')$$,
  '23514', null,
  'le thème d''une visite est toujours « Visite »'
);

-- 2. Bob propose une visite à Lucien.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

insert into visit_ids (label, activity_id)
  select 'bob', public.propose_visit(
    '46000000-0000-0000-0000-000000000001',
    now() + interval '2 days', now() + interval '2 days 1 hour', 'Je passe avec des gâteaux'
  );

select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id
    where v.label = 'bob' and a.type = 'visite' and a.organization_id is null and a.location is null
      and a.theme = 'Visite' and a.created_by = '16000000-0000-0000-0000-0000000000b2'
      and a.care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  1,
  'propose_visit crée une visite sans structure ni lieu, au nom de Bob'
);

select is(
  (select title from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  'Visite de Bob',
  'le titre de la visite porte le pseudo du visiteur'
);

select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'bob' and r.care_recipient_id = '46000000-0000-0000-0000-000000000001'
      and r.status = 'proposee' and r.registered_by = '16000000-0000-0000-0000-0000000000b2'
      and r.task_id is null),
  1,
  'propose_visit crée une inscription proposee pour Lucien, sans tâche'
);

-- Un champ « lieu » laissé vide ou rempli d'espaces n'est pas un lieu.
insert into visit_ids (label, activity_id)
  select 'bob-blanc', public.propose_visit(
    '46000000-0000-0000-0000-000000000001',
    now() + interval '3 days', now() + interval '3 days 1 hour', '', ''
  );

select is(
  (select a.location from public.activities a join visit_ids v on v.activity_id = a.id
    where v.label = 'bob-blanc'),
  null,
  'un lieu vide, pour une visite de la famille, reste sans lieu'
);

-- Un visiteur sans pseudo donne quand même un nom à la visite : le prénom de son
-- nom complet, sinon ce qui précède l'arobase de son adresse.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000aa","role":"authenticated"}';
insert into visit_ids (label, activity_id)
  select 'ines', public.propose_visit(
    '46000000-0000-0000-0000-000000000001',
    now() + interval '6 days', now() + interval '6 days 1 hour', ''
  );
select is(
  (select title from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'ines'),
  'Visite de Ines',
  'sans pseudo, le titre prend le prénom du nom complet'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a9","role":"authenticated"}';
insert into visit_ids (label, activity_id)
  select 'hugo', public.propose_visit(
    '46000000-0000-0000-0000-000000000001',
    now() + interval '6 days', now() + interval '6 days 1 hour', ''
  );
select is(
  (select title from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'hugo'),
  'Visite',
  'sans pseudo ni nom complet, le titre reste « Visite » : l''adresse n''est jamais montrée'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 3. Qui propose.
select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '2 days', now() + interval '2 days 1 hour', '')$$,
  '42501', null,
  'Bob ne propose pas de visite à Marthe, dont il n''est pas du cercle'
);

select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000001',
      now() + interval '2 days 1 hour', now() + interval '2 days', '')$$,
  '22023', null,
  'une visite ne finit pas avant de commencer'
);

select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000001',
      now() - interval '1 hour', now() + interval '1 hour', '')$$,
  '22023', null,
  'une visite ne commence pas dans le passé'
);

select throws_ok(
  $$insert into public.activities (title, starts_at, ends_at, theme, type, care_recipient_id, created_by)
    values ('Visite directe', now() + interval '1 day', now() + interval '1 day 1 hour',
            'Visite', 'visite', '46000000-0000-0000-0000-000000000001',
            '16000000-0000-0000-0000-0000000000b2')$$,
  '42501', null,
  'l''API n''insère pas une visite en direct : seule propose_visit le fait'
);

select throws_ok(
  $$update public.activities set type = 'visite' where id = '36000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'l''API ne change pas le type d''une activité'
);

-- 4. Qui lit.
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  1,
  'Bob lit la visite qu''il a proposée'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  1,
  'Carl, du cercle de Lucien, lit la visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  1,
  'le compte Aîné de Lucien lit la visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  0,
  'Dora, d''un autre cercle, ne lit pas la visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'bob'),
  0,
  'le personnel d''une autre structure ne lit pas la visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities where id = '36000000-0000-0000-0000-000000000001'),
  1,
  'un compte sans lien lit toujours une activité ordinaire'
);

-- 5. Seule la personne aidée répond à une visite. Lucien a un compte Aîné : ni
--    Bob, qui l'a proposée, ni le cercle ne répondent à sa place.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
update public.registrations r set status = 'acceptee'
  from visit_ids v
  where v.label = 'bob' and r.activity_id = v.activity_id;

select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'bob'),
  'proposee',
  'Bob n''accepte pas la visite qu''il a proposée à une personne qui a un compte'
);

-- Il ne la retire pas non plus : la personne aidée seule y répond.
delete from public.registrations r using visit_ids v
  where v.label = 'bob-blanc' and r.activity_id = v.activity_id;
select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'bob-blanc'),
  1,
  'Bob ne supprime pas l''inscription de la visite qu''il a proposée'
);

-- Une visite acceptée ne crée aucune tâche d'accompagnement.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
update public.registrations r set status = 'acceptee'
  from visit_ids v
  where v.label = 'bob' and r.activity_id = v.activity_id;

select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'bob' and r.status = 'acceptee' and r.task_id is null),
  1,
  'Lucien accepte la visite : l''inscription est acceptee, sans tâche liée'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select count(*)::int from public.tasks
    where care_recipient_id = '46000000-0000-0000-0000-000000000001' and type = 'accompagnement'),
  0,
  'aucune tâche d''accompagnement pour une visite acceptée'
);

-- La réponse donnée ne se défait pas par le cercle : ni refus, ni suppression.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
update public.registrations r set status = 'refusee'
  from visit_ids v
  where v.label = 'bob' and r.activity_id = v.activity_id;
delete from public.registrations r using visit_ids v
  where v.label = 'bob' and r.activity_id = v.activity_id;

select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'bob'),
  'acceptee',
  'le cercle ne change ni ne supprime la réponse de la personne aidée à une visite'
);

-- 6. Une inscription à une visite ne vise que la personne aidée de la visite.
--    Carl est du cercle de Lucien et de celui de Marthe : seule la règle propre
--    aux visites l'arrête, pas l'appartenance au cercle.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  format($$insert into public.registrations (activity_id, care_recipient_id, registered_by)
    values (%L, '46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000c3')$$,
    (select activity_id from visit_ids where label = 'bob')),
  '42501', null,
  'un membre des deux cercles n''inscrit pas Marthe à la visite de Lucien'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select throws_ok(
  format($$insert into public.registrations (activity_id, care_recipient_id, registered_by)
    values (%L, '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000f6')$$,
    (select activity_id from visit_ids where label = 'bob')),
  '42501', null,
  'un compte sans lien n''inscrit personne à une visite'
);

-- Un visiteur qui quitte le cercle ne lit plus la visite qu'il avait proposée.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
insert into visit_ids (label, activity_id)
  select 'carl', public.propose_visit(
    '46000000-0000-0000-0000-000000000001',
    now() + interval '5 days', now() + interval '5 days 1 hour', ''
  );
reset role;
delete from public.circle_members
  where care_recipient_id = '46000000-0000-0000-0000-000000000001'
    and profile_id = '16000000-0000-0000-0000-0000000000c3';
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'carl'),
  0,
  'un visiteur sorti du cercle ne lit plus sa visite'
);

-- Quand le compte du visiteur est supprimé, la visite reste dans l'agenda et le
-- journal de la personne aidée, sans auteur (décision de Terence, 6 décembre).
reset role;
delete from auth.users where id = '16000000-0000-0000-0000-0000000000c3';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id
    where v.label = 'carl' and a.created_by is null),
  1,
  'la visite survit à la suppression du compte du visiteur, sans auteur'
);
select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'carl' and r.registered_by is null and r.care_recipient_id = '46000000-0000-0000-0000-000000000001'),
  1,
  'son inscription survit aussi'
);
set local role authenticated;

-- 7. La structure propose une visite à l'une de ses résidentes.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '4 days', now() + interval '4 days 1 hour', '')$$,
  '22023', null,
  'une visite de la structure garde son lieu : sans lieu, elle est refusée'
);

select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '4 days', now() + interval '4 days 1 hour', '', '   ')$$,
  '22023', null,
  'un lieu fait d''espaces ne vaut pas un lieu pour la structure'
);

select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '4 days', now() + interval '4 days 1 hour', '', U&'\00A0\2003')$$,
  '22023', null,
  'un lieu fait d''espaces insécables ne vaut pas un lieu non plus'
);

insert into visit_ids (label, activity_id)
  select 'alice', public.propose_visit(
    '46000000-0000-0000-0000-000000000002',
    now() + interval '4 days', now() + interval '4 days 1 hour', '', 'Chambre 12'
  );

select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id
    where v.label = 'alice' and a.organization_id = '26000000-0000-0000-0000-000000000001'
      and a.created_by = '16000000-0000-0000-0000-0000000000a1'),
  1,
  'le personnel propose une visite à une résidente, rattachée à sa structure'
);

select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000001',
      now() + interval '4 days', now() + interval '4 days 1 hour', '')$$,
  '42501', null,
  'le personnel ne propose pas de visite à une personne qu''il n''héberge pas'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'alice'),
  1,
  'Dora, du cercle de Marthe, lit la visite proposée par la structure'
);

-- Marthe n'a pas de compte Aîné : son cercle répond pour elle, comme pour une activité.
update public.registrations r set status = 'acceptee'
  from visit_ids v
  where v.label = 'alice' and r.activity_id = v.activity_id;

select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'alice'),
  'acceptee',
  'sans compte Aîné, le cercle répond à la visite proposée à la personne aidée'
);

-- Sans compte Aîné, le cercle répond à la place de la personne aidée, sauf le
-- visiteur : il ne répond pas à sa propre visite (décision de Terence).
insert into visit_ids (label, activity_id)
  select 'dora', public.propose_visit(
    '46000000-0000-0000-0000-000000000002',
    now() + interval '7 days', now() + interval '7 days 1 hour', ''
  );
update public.registrations r set status = 'acceptee'
  from visit_ids v
  where v.label = 'dora' and r.activity_id = v.activity_id;
delete from public.registrations r using visit_ids v
  where v.label = 'dora' and r.activity_id = v.activity_id;
select is(
  (select r.status::text from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'dora'),
  'proposee',
  'le visiteur ne répond pas à sa propre visite, ni ne supprime son inscription'
);

-- Un autre membre du cercle supprime l'inscription, mais ne la réinsère pas à la
-- main : seule propose_visit crée l'inscription d'une visite.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
delete from public.registrations r using visit_ids v
  where v.label = 'dora' and r.activity_id = v.activity_id;
select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'dora'),
  0,
  'sans compte Aîné, un autre membre du cercle supprime l''inscription d''une visite'
);
select throws_ok(
  format($$insert into public.registrations (activity_id, care_recipient_id, registered_by)
    values (%L, '46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-0000000000c3')$$,
    (select activity_id from visit_ids where label = 'dora')),
  '42501', null,
  'le cercle ne réinsère pas à la main l''inscription d''une visite'
);
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

-- Deux photos déjà déposées dans le dossier de la visite d'Alice.
reset role;
insert into storage.objects (bucket_id, name)
  select 'activity-photos', activity_id::text || '/' || n from visit_ids, (values ('a.png'), ('b.png')) as f(n)
  where label = 'alice';
set local role authenticated;
-- Une visite de structure a un lieu : sans le saut du trigger, elle créerait une tâche.
select is(
  (select count(*)::int from public.tasks
    where care_recipient_id = '46000000-0000-0000-0000-000000000002' and type = 'accompagnement'),
  0,
  'aucune tâche d''accompagnement pour une visite de structure acceptée'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a8","role":"authenticated"}';
-- Gina est du personnel de la structure sans être du cercle de Marthe : seule la
-- branche « structure » de la politique de lecture lui ouvre la visite d'Alice.
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'alice'),
  1,
  'un second membre du personnel lit la visite de sa structure'
);

-- Elle ne la modifie ni ne la supprime : seule propose_visit écrit une visite.
-- Une politique qui refuse filtre les lignes sans lever d'erreur : on relit la visite.
update public.activities a set title = 'Faux titre', location = null
  from visit_ids v where v.label = 'alice' and a.id = v.activity_id;
delete from public.activities a
  using visit_ids v where v.label = 'alice' and a.id = v.activity_id;

select is(
  (select a.title || ' / ' || a.location from public.activities a
    join visit_ids v on v.activity_id = a.id where v.label = 'alice'),
  'Visite de Alice / Chambre 12',
  'le personnel ne modifie pas, et ne supprime pas, la visite proposée par sa structure'
);

select is(
  (select count(*)::int from public.registrations r join visit_ids v on v.activity_id = r.activity_id
    where v.label = 'alice'),
  1,
  'la visite supprimée à tort emporterait son inscription : elle est toujours là'
);

select throws_ok(
  format($$insert into storage.objects (bucket_id, name, owner_id)
    values ('activity-photos', %L, '16000000-0000-0000-0000-0000000000a8')$$,
    (select activity_id::text from visit_ids where label = 'alice') || '/photo.png'),
  '42501', null,
  'le personnel ne dépose pas de photo dans le dossier d''une visite'
);

update storage.objects o set name = o.name || '.vole'
  from visit_ids v where v.label = 'alice' and o.name = v.activity_id::text || '/a.png';
select is(
  (select count(*)::int from storage.objects o join visit_ids v on o.name = v.activity_id::text || '/a.png'
    where v.label = 'alice'),
  1,
  'le personnel ne renomme pas une photo du dossier d''une visite'
);

-- Supabase refuse la suppression directe d'un objet sauf avec ce réglage.
set local storage.allow_delete_query = 'true';
delete from storage.objects o using visit_ids v
  where v.label = 'alice' and o.name = v.activity_id::text || '/b.png';
select is(
  (select count(*)::int from storage.objects o join visit_ids v on o.name = v.activity_id::text || '/b.png'
    where v.label = 'alice'),
  1,
  'le personnel ne supprime pas une photo du dossier d''une visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'alice'),
  0,
  'le personnel d''une autre structure ne lit pas la visite'
);

-- 7 bis. Sans accès actif (essai fini, abonnement annulé, #260), le cercle ne
--    propose plus de visite : la fonction contourne la RLS, elle vérifie donc
--    l'accès elle-même. Le personnel de la structure garde sa porte, comme pour
--    les autres données de la personne aidée.
reset role;
update public.subscriptions set trial_ends_at = now() - interval '1 day'
  where care_recipient_id = '46000000-0000-0000-0000-000000000002';
set local role authenticated;

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '8 days', now() + interval '8 days 1 hour', '')$$,
  'P0001', 'L''accès de ce cercle est suspendu. L''aidant principal peut le rouvrir depuis l''abonnement.',
  'sans accès actif, le cercle ne propose pas de visite'
);

set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000002',
      now() + interval '8 days', now() + interval '8 days 1 hour', '', 'Chambre 12')$$,
  'sans accès actif, le personnel de la structure propose toujours une visite à sa résidente'
);

-- La lecture suit la même règle : le cercle sans accès actif ne lit plus les
-- visites de la personne aidée, le personnel de la structure garde les siennes.
select is(
  (select count(*)::int from public.activities a join visit_ids v on v.activity_id = a.id where v.label = 'alice'),
  1,
  'sans accès actif, le personnel de la structure lit toujours sa visite'
);
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select count(*)::int from public.activities a where a.type = 'visite'
    and a.care_recipient_id = '46000000-0000-0000-0000-000000000002'),
  0,
  'sans accès actif, le cercle ne lit plus les visites de la personne aidée'
);

-- 8. Hors connexion.
set local role anon;
select throws_ok(
  $$select public.propose_visit('46000000-0000-0000-0000-000000000001',
      now() + interval '2 days', now() + interval '2 days 1 hour', '')$$,
  '42501', null,
  'un visiteur anonyme ne propose rien'
);

select * from finish();
rollback;
