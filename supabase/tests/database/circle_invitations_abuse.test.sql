-- Tests pgTAP du durcissement des invitations au cercle (migration
-- 20261207100100_circle_invitations_hardening.sql) :
-- 1. Lecture restreinte à l'aidant principal (créateur ou principal accepté) et
--    au destinataire sur sa propre ligne acceptée (`accepted_by = auth.uid()`).
-- 2. Plafond par adresse invitée sur 24 heures : 2 par couple
--    (care_recipient_id, email) et 5 tous cercles confondus, vérifiés avant
--    révocation de l'invitation en attente.
-- Lancer : npx supabase test db
begin;
select plan(14);

-- Données posées en superutilisateur :
-- Paul a créé Rose (sans ligne dans circle_members). Léa est principale de Rose
-- (a accepté). Mia est simple membre de Rose (a accepté, ajoutée sans
-- invitation). Ana rejoint Rose via une invitation (accepted_by = Ana). Zoé a
-- créé 6 personnes aidées (Jean-1 à Jean-6) pour tester le plafond inter-cercles.
insert into auth.users (id, email, raw_user_meta_data) values
  ('1d000000-0000-0000-0000-0000000000a1', 'paul-abuse@example.test', '{"display_name":"Paul"}'),
  ('1d000000-0000-0000-0000-0000000000e5', 'lea-abuse@example.test', '{"display_name":"Léa"}'),
  ('1d000000-0000-0000-0000-0000000000b2', 'mia-abuse@example.test', '{"display_name":"Mia"}'),
  ('1d000000-0000-0000-0000-0000000000c3', 'ana-abuse@example.test', '{"display_name":"Ana"}'),
  ('1d000000-0000-0000-0000-0000000000d4', 'zoe-abuse@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('4d000000-0000-0000-0000-000000000001', 'Rose', '1d000000-0000-0000-0000-0000000000a1'),
  ('4d000000-0000-0000-0000-000000000011', 'Jean-1', '1d000000-0000-0000-0000-0000000000d4'),
  ('4d000000-0000-0000-0000-000000000012', 'Jean-2', '1d000000-0000-0000-0000-0000000000d4'),
  ('4d000000-0000-0000-0000-000000000013', 'Jean-3', '1d000000-0000-0000-0000-0000000000d4'),
  ('4d000000-0000-0000-0000-000000000014', 'Jean-4', '1d000000-0000-0000-0000-0000000000d4'),
  ('4d000000-0000-0000-0000-000000000015', 'Jean-5', '1d000000-0000-0000-0000-0000000000d4'),
  ('4d000000-0000-0000-0000-000000000016', 'Jean-6', '1d000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('4d000000-0000-0000-0000-000000000001', '1d000000-0000-0000-0000-0000000000e5', 'principal', now()),
  ('4d000000-0000-0000-0000-000000000001', '1d000000-0000-0000-0000-0000000000b2', 'membre', now());

-- Trois invitations pour Rose : une en attente, une révoquée, une pour Ana.
-- Posées il y a 2 heures pour ne pas peser sur le plafond horaire de Paul.
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by, created_at, revoked_at) values
  ('4d000000-0000-0000-0000-000000000001', 'pending@example.test',
   sha256(convert_to('tok-abuse-pending', 'UTF8')), '1d000000-0000-0000-0000-0000000000a1',
   now() - interval '2 hours', null),
  ('4d000000-0000-0000-0000-000000000001', 'revoked@example.test',
   sha256(convert_to('tok-abuse-revoked', 'UTF8')), '1d000000-0000-0000-0000-0000000000a1',
   now() - interval '2 hours', now() - interval '1 hour'),
  ('4d000000-0000-0000-0000-000000000001', 'ana@example.test',
   sha256(convert_to('tok-abuse-ana', 'UTF8')), '1d000000-0000-0000-0000-0000000000a1',
   now() - interval '2 hours', null);

-- Ana rejoint Rose avec son jeton : sa ligne porte désormais accepted_by = Ana.
set local role authenticated;
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select public.accept_circle_invitation('tok-abuse-ana');

-- 1. Lecture restreinte sur circle_invitations.
-- Mia, simple membre sans invitation acceptée à son nom, ne lit aucune ligne.
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'),
  0, 'un simple membre ne lit aucune ligne de circle_invitations');

-- Paul, créateur de Rose, lit toutes les invitations (en attente, révoquée, acceptée).
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'),
  3, 'le créateur lit toutes les invitations du cercle');

-- Léa, principale acceptée (non créatrice), lit toutes les invitations du cercle.
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'),
  3, 'un principal accepté lit toutes les invitations du cercle');

-- Ana, destinataire ayant accepté, lit uniquement sa propre ligne.
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'),
  1, 'le destinataire qui a accepté ne lit qu''une seule invitation');
select is(
  (select email from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'),
  'ana@example.test', 'le destinataire qui a accepté lit sa propre ligne');

-- 2. Plafond de 2 envois par 24 heures pour le même couple (care_recipient_id, email).
create temp table abuse_created (label text, id uuid, token text, expires_at timestamptz);
grant all on abuse_created to authenticated;

set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$insert into abuse_created (label, id, token, expires_at)
    select 'spam-1', id, token, expires_at from public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000001', 'spam@example.test')$$,
  'le 1er envoi à une adresse pour ce proche passe');
select lives_ok(
  $$insert into abuse_created (label, id, token, expires_at)
    select 'spam-2', id, token, expires_at from public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000001', '  SPAM@Example.TEST ')$$,
  'le 2e envoi à la même adresse (normalisée) pour ce proche passe');
select throws_ok(
  $$select public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000001', 'spam@example.test')$$,
  '54000', 'too many invitations for this email today',
  'le 3e envoi en 24 heures à la même adresse pour ce proche est refusé');

reset role;
select ok(
  (select ci.revoked_at is null from public.circle_invitations ci
     join abuse_created a on a.id = ci.id where a.label = 'spam-2'),
  'la 2e invitation en attente reste non révoquée quand le 3e envoi échoue');
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000001'
      and email = 'spam@example.test'),
  2, 'aucune 3e ligne n''est créée pour cette adresse');

-- Passé 24 heures, le couple (care_recipient_id, email) peut inviter de nouveau.
update public.circle_invitations
   set created_at = now() - interval '25 hours'
 where care_recipient_id = '4d000000-0000-0000-0000-000000000001'
   and email = 'spam@example.test';

set local role authenticated;
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$select public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000001', 'spam@example.test')$$,
  'après 24 heures, l''adresse peut être invitée de nouveau pour ce proche');

-- 3. Plafond de 5 envois par 24 heures pour une même adresse tous cercles confondus.
set local request.jwt.claims = '{"sub":"1d000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select public.create_circle_invitation('4d000000-0000-0000-0000-000000000011', 'multi@example.test');
select public.create_circle_invitation('4d000000-0000-0000-0000-000000000012', 'multi@example.test');
select public.create_circle_invitation('4d000000-0000-0000-0000-000000000013', 'multi@example.test');
select public.create_circle_invitation('4d000000-0000-0000-0000-000000000014', 'multi@example.test');

select lives_ok(
  $$select public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000015', 'multi@example.test')$$,
  'le 5e envoi en 24 heures à la même adresse sur 5 cercles passe');
select throws_ok(
  $$select public.create_circle_invitation(
      '4d000000-0000-0000-0000-000000000016', 'multi@example.test')$$,
  '54000', 'too many invitations for this email today',
  'le 6e envoi en 24 heures à la même adresse depuis un autre cercle est refusé');

reset role;
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4d000000-0000-0000-0000-000000000016'
      and email = 'multi@example.test'),
  0, 'aucune invitation n''est créée sur le 6e cercle');

select finish();
rollback;
