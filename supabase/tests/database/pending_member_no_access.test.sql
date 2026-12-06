-- Tests pgTAP de la fermeture de l'invitation à l'ancienne (migration
-- 20261206113000_close_pending_circle_members.sql, #158).
--
-- Un invité qui n'a pas accepté (ligne de circle_members sans joined_at) ne lit
-- ni n'écrit rien du cercle. Plus personne ne crée de ligne en attente par
-- l'API : on invite par lien (circle_invitations, #13). Seul le créateur de la
-- personne aidée s'inscrit lui-même principal. Les lignes en attente qui
-- existent déjà restent visibles comme « Invité » jusqu'à leur retrait.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(30);

-- Données posées en superutilisateur. Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté). Ivan a une ligne en attente à l'ancienne, Hugo
-- aussi, avec le rôle principal. Zoé n'a aucun lien avec Rose. Ana a reçu un
-- lien d'invitation. Rose a une tâche et une inscription à l'activité d'Alba.
insert into auth.users (id, email, raw_user_meta_data) values
  ('15800000-0000-0000-0000-0000000000a1', 'paul-attente@example.test', '{"display_name":"Paul"}'),
  ('15800000-0000-0000-0000-0000000000b2', 'mia-attente@example.test', '{"display_name":"Mia"}'),
  ('15800000-0000-0000-0000-0000000000c3', 'ivan-attente@example.test', '{"display_name":"Ivan"}'),
  ('15800000-0000-0000-0000-0000000000d4', 'zoe-attente@example.test', '{"display_name":"Zoé"}'),
  ('15800000-0000-0000-0000-0000000000e5', 'ana-attente@example.test', '{"display_name":"Ana"}'),
  ('15800000-0000-0000-0000-0000000000f6', 'hugo-attente@example.test', '{"display_name":"Hugo"}'),
  ('15800000-0000-0000-0000-0000000000a7', 'alba-attente@example.test', '{"display_name":"Alba"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('45800000-0000-0000-0000-000000000001', 'Rose', '15800000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000c3', 'membre', null),
  ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000f6', 'principal', null);

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('65800000-0000-0000-0000-000000000001', '45800000-0000-0000-0000-000000000001',
   'Rendez-vous chez le médecin', 'rdv', '15800000-0000-0000-0000-0000000000a1');

insert into public.organizations (id, name, type, address) values
  ('25800000-0000-0000-0000-000000000001', 'Club des Peupliers', 'association', '5 rue des Peupliers, Arras');

insert into public.organization_staff (profile_id, organization_id) values
  ('15800000-0000-0000-0000-0000000000a7', '25800000-0000-0000-0000-000000000001');

insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('35800000-0000-0000-0000-000000000001', '25800000-0000-0000-0000-000000000001', 'Atelier mémoire',
   now() + interval '3 days', now() + interval '3 days 2 hours', 'Salle des fêtes', 10, 'Mémoire');

insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('55800000-0000-0000-0000-000000000001', '35800000-0000-0000-0000-000000000001',
   '45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000a1', 'proposee');

-- Un lien connu : la fonction ne vérifie pas la forme du jeton, seule l'empreinte compte.
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by) values
  ('45800000-0000-0000-0000-000000000001', 'ana-attente@example.test',
   sha256(convert_to('tok-158-ana', 'UTF8')), '15800000-0000-0000-0000-0000000000a1');

set local role authenticated;

-- 1. Ivan, invité qui n'a pas accepté : il ne lit rien du cercle.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select ok(not public.is_in_circle('45800000-0000-0000-0000-000000000001'),
  'is_in_circle ne compte pas un invité qui n''a pas accepté');
select is((select count(*)::int from public.care_recipients
            where id = '45800000-0000-0000-0000-000000000001'),
  0, 'un invité qui n''a pas accepté ne lit pas la fiche');
select is((select count(*)::int from public.tasks
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'),
  0, 'un invité qui n''a pas accepté ne lit pas les tâches');
select is((select count(*)::int from public.registrations
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'),
  0, 'un invité qui n''a pas accepté ne lit pas les inscriptions');
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'
              and profile_id <> '15800000-0000-0000-0000-0000000000c3'),
  0, 'un invité qui n''a pas accepté ne lit pas les autres membres');
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'
              and profile_id = '15800000-0000-0000-0000-0000000000c3'
              and joined_at is null),
  1, 'un invité lit encore sa propre ligne en attente');

-- 2. Ivan n'écrit rien dans le cercle.
--    Un update refusé par la RLS ne lève pas d'erreur : on relit la fiche.
update public.care_recipients set full_name = 'Fiche modifiée'
 where id = '45800000-0000-0000-0000-000000000001';
reset role;
select is((select full_name from public.care_recipients
            where id = '45800000-0000-0000-0000-000000000001'),
  'Rose', 'un invité qui n''a pas accepté ne modifie pas la fiche');
set local role authenticated;

select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('45800000-0000-0000-0000-000000000001', 'Acheter du pain', 'course',
            '15800000-0000-0000-0000-0000000000c3')$$,
  '42501', null,
  'un invité qui n''a pas accepté n''ajoute pas de tâche');
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values ('35800000-0000-0000-0000-000000000001', '45800000-0000-0000-0000-000000000001',
            '15800000-0000-0000-0000-0000000000c3', 'proposee')$$,
  '42501', null,
  'un invité qui n''a pas accepté n''inscrit pas la personne aidée');
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000d4', 'membre')$$,
  '42501', null,
  'un invité qui n''a pas accepté n''invite personne');

-- 3. L'ancien chemin d'acceptation est fermé : Ivan ne remplit pas lui-même
--    son joined_at. Il rejoint par un lien, comme Ana plus bas.
select throws_ok(
  $$update public.circle_members set joined_at = now()
     where care_recipient_id = '45800000-0000-0000-0000-000000000001'
       and profile_id = '15800000-0000-0000-0000-0000000000c3'$$,
  '42501', null,
  'un invité ne remplit plus lui-même son joined_at');

-- Hugo, invité en principal à l'ancienne : il ne devient pas principal en
-- remplissant son joined_at.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select throws_ok(
  $$update public.circle_members set joined_at = now()
     where care_recipient_id = '45800000-0000-0000-0000-000000000001'
       and profile_id = '15800000-0000-0000-0000-0000000000f6'$$,
  '42501', null,
  'un invité principal ne remplit plus lui-même son joined_at');

reset role;
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'
              and profile_id in ('15800000-0000-0000-0000-0000000000c3', '15800000-0000-0000-0000-0000000000f6')
              and joined_at is null),
  2, 'les lignes en attente restent en attente');
set local role authenticated;

-- 4. Mia, membre qui a accepté, ne crée plus de ligne en attente.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000d4', 'membre')$$,
  '42501', null,
  'un membre ne crée plus de ligne en attente pour un autre compte');

-- 5. Paul, principal et créateur de Rose, non plus.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000d4', 'membre')$$,
  '42501', null,
  'le principal ne crée plus de ligne en attente pour un autre compte');
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
    values ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000d4', 'membre', now())$$,
  '42501', null,
  'le principal n''ajoute pas un autre compte comme s''il avait accepté');

-- Le principal voit encore les lignes en attente, affichées « Invité ».
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'
              and joined_at is null),
  2, 'le principal voit encore les lignes en attente');

-- 6. Zoé crée sa propre personne aidée et s'inscrit principal, comme l'app.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000d4","role":"authenticated"}';
insert into public.care_recipients (id, full_name, created_by) values
  ('45800000-0000-0000-0000-000000000002', 'Jean', '15800000-0000-0000-0000-0000000000d4');

select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role)
    values ('45800000-0000-0000-0000-000000000002', '15800000-0000-0000-0000-0000000000d4', 'principal')$$,
  '42501', null,
  'le créateur ne s''inscrit pas en attente');
select lives_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
    values ('45800000-0000-0000-0000-000000000002', '15800000-0000-0000-0000-0000000000d4', 'principal', now())$$,
  'le créateur s''inscrit principal de son cercle');
select throws_ok(
  $$insert into public.circle_members (care_recipient_id, profile_id, role, joined_at)
    values ('45800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-0000000000d4', 'principal', now())$$,
  '42501', null,
  'un compte ne s''inscrit pas dans le cercle d''une personne aidée qu''il n''a pas créée');

-- 7. Ana rejoint par le lien : l'acceptation marche encore.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-158-ana')),
  'joined|45800000-0000-0000-0000-000000000001', 'l''invité rejoint le cercle par le lien');
select is((select full_name from public.care_recipients
            where id = '45800000-0000-0000-0000-000000000001'),
  'Rose', 'après avoir rejoint par le lien, l''invité lit la fiche');

-- 8. Mia, membre qui a accepté, garde tous ses accès.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select ok(public.is_in_circle('45800000-0000-0000-0000-000000000001'),
  'is_in_circle compte un membre qui a accepté');
select is((select count(*)::int from public.tasks
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'),
  1, 'un membre qui a accepté lit les tâches');
select is((select count(*)::int from public.registrations
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'),
  1, 'un membre qui a accepté lit les inscriptions');
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'),
  5, 'un membre qui a accepté lit tous les membres, invités compris');
select lives_ok(
  $$update public.care_recipients set city = 'Arras'
     where id = '45800000-0000-0000-0000-000000000001'$$,
  'un membre qui a accepté peut modifier la fiche');
select is((select city from public.care_recipients
            where id = '45800000-0000-0000-0000-000000000001'),
  'Arras', 'la fiche est bien modifiée');
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('45800000-0000-0000-0000-000000000001', 'Acheter du pain', 'course',
            '15800000-0000-0000-0000-0000000000b2')$$,
  'un membre qui a accepté ajoute une tâche');

-- 9. Ivan retire lui-même sa ligne en attente : elle disparaît.
set local request.jwt.claims = '{"sub":"15800000-0000-0000-0000-0000000000c3","role":"authenticated"}';
delete from public.circle_members
 where care_recipient_id = '45800000-0000-0000-0000-000000000001'
   and profile_id = '15800000-0000-0000-0000-0000000000c3';
reset role;
select is((select count(*)::int from public.circle_members
            where care_recipient_id = '45800000-0000-0000-0000-000000000001'
              and profile_id = '15800000-0000-0000-0000-0000000000c3'),
  0, 'un invité retire encore sa propre ligne en attente');

select * from finish();
rollback;
