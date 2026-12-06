-- Tests pgTAP du blocage par l'abonnement (#260, après #256) : sans accès actif
-- (essai fini, abonnement annulé), le cercle et le compte Aîné ne lisent ni
-- n'écrivent plus les tâches, inscriptions, nouvelles du journal et Carnets du
-- mois de la personne aidée. Les structures gardent leur comportement actuel.
-- Lancer : npx supabase test db
begin;
select plan(41);

-- Paula, aidante principale d'Éliane ; Marc, membre du cercle ; Éliane, le
-- compte Aîné lié ; Samir, personnel de l'EHPAD où réside Éliane ; Stella,
-- personnel d'une association qui propose l'atelier A.
insert into auth.users (id, email, raw_user_meta_data) values
  ('18000000-0000-0000-0000-0000000000a1', 'paula-blocage@example.test', '{"display_name":"Paula"}'),
  ('18000000-0000-0000-0000-0000000000b2', 'marc-blocage@example.test', '{"display_name":"Marc"}'),
  ('18000000-0000-0000-0000-0000000000c3', 'eliane-blocage@example.test', '{"display_name":"Eliane"}'),
  ('18000000-0000-0000-0000-0000000000d4', 'samir-blocage@example.test', '{"display_name":"Samir"}'),
  ('18000000-0000-0000-0000-0000000000e5', 'stella-blocage@example.test', '{"display_name":"Stella"}');

insert into public.organizations (id, name, type, address) values
  ('28000000-0000-0000-0000-000000000001', 'EHPAD du Blocage', 'ehpad', '1 rue des Tests, Arras'),
  ('28000000-0000-0000-0000-000000000002', 'Association du Blocage', 'association', '2 rue des Tests, Arras');
insert into public.organization_staff (profile_id, organization_id) values
  ('18000000-0000-0000-0000-0000000000d4', '28000000-0000-0000-0000-000000000001'),
  ('18000000-0000-0000-0000-0000000000e5', '28000000-0000-0000-0000-000000000002');

insert into public.care_recipients (id, full_name, ehpad_id, created_by, account_id) values
  ('48000000-0000-0000-0000-000000000001', 'Éliane', '28000000-0000-0000-0000-000000000001',
   '18000000-0000-0000-0000-0000000000a1', '18000000-0000-0000-0000-0000000000c3');
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000b2', 'membre', now());

-- A : atelier de l'association (inscription 1) ; B, C et D : ateliers de l'EHPAD.
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('38000000-0000-0000-0000-00000000000a', '28000000-0000-0000-0000-000000000002', 'Peinture', now() + interval '1 day', now() + interval '1 day 2 hours', 'Salle 1', 10, 'Peinture'),
  ('38000000-0000-0000-0000-00000000000b', '28000000-0000-0000-0000-000000000001', 'Chant', now() + interval '2 days', now() + interval '2 days 2 hours', 'Salle 2', 10, 'Chant'),
  ('38000000-0000-0000-0000-00000000000c', '28000000-0000-0000-0000-000000000001', 'Loto', now() + interval '3 days', now() + interval '3 days 2 hours', 'Salle 3', 10, 'Jeux'),
  ('38000000-0000-0000-0000-00000000000d', '28000000-0000-0000-0000-000000000001', 'Gym', now() + interval '4 days', now() + interval '4 days 2 hours', 'Salle 4', 10, 'Sport');
insert into public.registrations (id, activity_id, care_recipient_id, registered_by, status) values
  ('58000000-0000-0000-0000-000000000001', '38000000-0000-0000-0000-00000000000a', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'proposee'),
  ('58000000-0000-0000-0000-000000000002', '38000000-0000-0000-0000-00000000000b', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'proposee');

insert into public.tasks (id, care_recipient_id, title, type, created_by) values
  ('68000000-0000-0000-0000-000000000001', '48000000-0000-0000-0000-000000000001', 'Rendez-vous', 'rdv', '18000000-0000-0000-0000-0000000000a1');
insert into public.journal_entries (id, ehpad_id, care_recipient_id, author_id, content) values
  ('78000000-0000-0000-0000-000000000001', '28000000-0000-0000-0000-000000000001', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000d4', 'Promenade');
insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title) values
  ('48000000-0000-0000-0000-000000000001', '2026-11', '48000000-0000-0000-0000-000000000001/2026-11.pdf', 'Novembre');
insert into storage.objects (bucket_id, name) values
  ('monthly-recaps', '48000000-0000-0000-0000-000000000001/2026-11.pdf');

-- Ce que voit un compte, dans l'ordre : tâches, inscriptions, journal, Carnets,
-- PDF des Carnets, membres du cercle, abonnement, fiche. Un seul appel par compte
-- et par état. Fonction ordinaire (droits de l'appelant, donc RLS appliquée),
-- annulée avec la transaction.
create function public.zz_snapshot() returns text language sql stable as $$
  select concat_ws(',',
    (select count(*) from public.tasks where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from public.registrations where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from public.journal_entries where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from public.monthly_recaps where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from storage.objects where bucket_id = 'monthly-recaps' and name like '48000000-0000-0000-0000-000000000001/%'),
    (select count(*) from public.circle_members where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from public.subscriptions where care_recipient_id = '48000000-0000-0000-0000-000000000001'),
    (select count(*) from public.care_recipients where id = '48000000-0000-0000-0000-000000000001'));
$$;

-- Nombre de lignes qu'un UPDATE ou un DELETE touche. Un refus par la RLS ne lève
-- aucune erreur : la ligne n'est plus visible, donc 0 ligne touchée.
create function public.zz_rows(q text) returns int language plpgsql as $$
declare n int;
begin
  execute q;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- 1. Accès actif (essai en cours) : rien ne change pour personne.
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '1,2,1,1,1,2,1,1', 'Essai en cours : Paula lit tout');

select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('48000000-0000-0000-0000-000000000001', 'Courses', 'course', '18000000-0000-0000-0000-0000000000a1')$$,
  'Essai en cours : Paula crée une tâche'
);
select lives_ok(
  $$select public.detach_care_recipient_ehpad('48000000-0000-0000-0000-000000000001')$$,
  'Essai en cours : Paula détache la fiche de son EHPAD'
);
select throws_ok(
  $$update public.care_recipients set ehpad_id = '28000000-0000-0000-0000-000000000001'
    where id = '48000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'Essai en cours : Paula ne peut pas rattacher directement un EHPAD'
);
reset role;
set local request.jwt.claims = '';
update public.care_recipients set ehpad_id = '28000000-0000-0000-0000-000000000001'
  where id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(public.zz_snapshot(), '2,2,1,1,1,2,1,1', 'Essai en cours : Marc lit tout');

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(public.zz_snapshot(), '0,2,1,1,1,0,1,1', 'Essai en cours : Éliane lit ses inscriptions, son journal et ses Carnets');

-- 2. Essai fini, sans abonnement : le cercle et le compte Aîné sont bloqués.
reset role;
update public.subscriptions set trial_ends_at = now() - interval '1 second'
  where care_recipient_id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,1,1',
  'Essai fini : Paula ne lit plus rien, sauf le cercle, l''abonnement et la fiche');

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,1,1', 'Essai fini : Marc non plus');

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,0,1,1', 'Essai fini : Éliane ne lit plus que sa fiche et son abonnement');

-- Les structures gardent leur comportement actuel.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(public.zz_snapshot(), '0,1,1,1,1,0,0,1',
  'Essai fini : Samir (EHPAD) lit toujours l''inscription, le journal et le Carnet de son résident');

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(public.zz_snapshot(), '0,1,0,0,0,0,0,0',
  'Essai fini : Stella (association) lit toujours les inscriptions de son atelier');

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  public.zz_rows($q$update public.registrations set status = 'acceptee' where id = '58000000-0000-0000-0000-000000000001'$q$),
  0, 'Essai fini : Éliane n''accepte plus une activité proposée'
);

-- Les écritures du cercle sont refusées. Un UPDATE ou un DELETE qui ne voit plus
-- la ligne n'en touche aucune : on compte les lignes touchées.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('48000000-0000-0000-0000-000000000001', 'Pharmacie', 'course', '18000000-0000-0000-0000-0000000000a1')$$,
  '42501', null, 'Essai fini : Paula ne crée plus de tâche'
);
select is(
  public.zz_rows($q$update public.tasks set title = 'Modifiée' where id = '68000000-0000-0000-0000-000000000001'$q$),
  0, 'Essai fini : Paula ne modifie plus de tâche'
);
select is(
  public.zz_rows($q$delete from public.tasks where id = '68000000-0000-0000-0000-000000000001'$q$),
  0, 'Essai fini : Paula ne supprime plus de tâche'
);
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values ('38000000-0000-0000-0000-00000000000c', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'proposee')$$,
  '42501', null, 'Essai fini : Paula ne propose plus d''activité'
);
select is(
  public.zz_rows($q$update public.registrations set status = 'acceptee' where id = '58000000-0000-0000-0000-000000000001'$q$),
  0, 'Essai fini : Paula ne modifie plus d''inscription'
);
select is(
  public.zz_rows($q$delete from public.registrations where id = '58000000-0000-0000-0000-000000000001'$q$),
  0, 'Essai fini : Paula ne supprime plus d''inscription'
);

-- Samir écrit toujours pour son résident ; Stella aussi pour son atelier.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select lives_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, content)
    values ('28000000-0000-0000-0000-000000000001', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000d4', 'Atelier chant')$$,
  'Essai fini : Samir écrit toujours une nouvelle du journal'
);
select is(
  public.zz_rows($q$update public.journal_entries set content = 'Promenade du matin' where id = '78000000-0000-0000-0000-000000000001'$q$),
  1, 'Essai fini : Samir modifie toujours sa nouvelle'
);
select lives_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values ('38000000-0000-0000-0000-00000000000d', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000d4', 'proposee')$$,
  'Essai fini : Samir inscrit toujours son résident à un atelier de l''EHPAD'
);
select is(
  public.zz_rows($q$delete from public.journal_entries where id = '78000000-0000-0000-0000-000000000001'$q$),
  1, 'Essai fini : Samir supprime toujours sa nouvelle'
);

-- 3. Abonnement annulé après l'essai : même blocage.
reset role;
update public.subscriptions set status = 'canceled'
  where care_recipient_id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,1,1', 'Abonnement annulé : Paula est bloquée');
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,0,1,1', 'Abonnement annulé : Éliane est bloquée');

-- 4. Impayé (past_due) : bloqué aussi, hypothèse de #256.
reset role;
update public.subscriptions set status = 'past_due'
  where care_recipient_id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,1,1', 'Impayé : Marc est bloqué');

-- 5. Paiement (active) : l'accès revient sans autre action. Les données n'ont
--    pas bougé (les entrées de Samir exceptées).
reset role;
update public.subscriptions set status = 'active'
  where care_recipient_id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;

set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '2,3,1,1,1,2,1,1', 'Après paiement : Paula retrouve tout');
select lives_ok(
  $$insert into public.tasks (care_recipient_id, title, type, created_by)
    values ('48000000-0000-0000-0000-000000000001', 'Pharmacie', 'course', '18000000-0000-0000-0000-0000000000a1')$$,
  'Après paiement : Paula crée une tâche'
);
select is(
  public.zz_rows($q$update public.registrations set status = 'refusee' where id = '58000000-0000-0000-0000-000000000001'$q$),
  1, 'Après paiement : Paula modifie une inscription'
);
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(public.zz_snapshot(), '0,3,1,1,1,0,1,1', 'Après paiement : Éliane retrouve ses lectures');
select is(
  public.zz_rows($q$update public.registrations set status = 'acceptee' where id = '58000000-0000-0000-0000-000000000002'$q$),
  1, 'Après paiement : Éliane accepte une activité proposée'
);

-- 6. Plus aucune ligne d'abonnement : pas d'accès non plus (has_active_access
--    vaut faux), mais l'aidante principale lit toujours sa fiche.
reset role;
delete from public.subscriptions where care_recipient_id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,0,1', 'Sans ligne d''abonnement : Paula est bloquée et lit sa fiche');

-- 7. Un membre bloqué ne se rouvre pas l'accès en se faisant passer pour du
--    personnel. Seul, il crée sa structure puis y propose une activité ou écrit
--    au journal ; il ne peut pas non plus rattacher la fiche à une structure.
select lives_ok(
  $$select public.create_organization('EHPAD de Paula', 'ehpad', '3 rue des Tests, Arras')$$,
  'Paula crée sa propre structure'
);
select throws_ok(
  $$update public.care_recipients set ehpad_id = public.my_organization_id()
    where id = '48000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'Paula ne rattache pas la fiche d''Éliane à une structure sans accès actif'
);
-- Un rattachement posé pendant l'essai (ici en superutilisateur) ne rend pas
-- l'accès à un compte du cercle devenu personnel de la structure.
reset role;
set local request.jwt.claims = '';
update public.care_recipients set ehpad_id = (select organization_id from public.organization_staff
    where profile_id = '18000000-0000-0000-0000-0000000000a1')
  where id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,2,0,1',
  'Paula, devenue personnel de la fiche, ne retrouve ni inscriptions, ni Carnets, ni PDF');
select lives_ok(
  $$insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme)
    values ('38000000-0000-0000-0000-0000000000e1', public.my_organization_id(), 'Mon atelier', now() + interval '5 days', now() + interval '5 days 2 hours', 'Salle 5', 10, 'Jeux')$$,
  'Paula crée un atelier dans sa structure'
);
select throws_ok(
  $$insert into public.registrations (activity_id, care_recipient_id, registered_by, status)
    values ('38000000-0000-0000-0000-0000000000e1', '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'proposee')$$,
  '42501', null, 'Paula n''inscrit pas Éliane à son propre atelier'
);
select throws_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, content)
    values (public.my_organization_id(), '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000a1', 'Faux')$$,
  '42501', null, 'Paula n''écrit pas dans le journal d''Éliane depuis sa structure'
);

-- Le compte Aîné lié ne compte pas non plus comme personnel de sa propre fiche.
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select lives_ok(
  $$select public.create_organization('Structure d''Éliane', 'ehpad', '4 rue des Tests, Arras')$$,
  'Éliane crée une structure'
);
reset role;
set local request.jwt.claims = '';
update public.care_recipients set ehpad_id = (select organization_id from public.organization_staff
    where profile_id = '18000000-0000-0000-0000-0000000000c3')
  where id = '48000000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"18000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(public.zz_snapshot(), '0,0,0,0,0,0,0,1',
  'Éliane, rattachée à une structure dont elle est le personnel, ne lit toujours que sa fiche');
select throws_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, content)
    values (public.my_organization_id(), '48000000-0000-0000-0000-000000000001', '18000000-0000-0000-0000-0000000000c3', 'Faux')$$,
  '42501', null, 'Éliane n''écrit pas dans son propre journal depuis sa structure'
);

-- 8. Un visiteur anonyme ne lit rien (inchangé).
set local role anon;
select throws_ok($$select count(*) from public.tasks$$, '42501', null, 'anon ne lit pas les tâches');

select * from finish();
rollback;
