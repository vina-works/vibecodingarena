-- Tests pgTAP de l'acceptation et de l'aperçu d'une invitation au cercle
-- (migrations 20261206100000_accept_circle_invitation.sql et
-- 20261206103000_circle_invitation_preview.sql, #13) : le jeton se
-- consomme une seule fois, l'invité rejoint en `membre`, l'aperçu ne consomme
-- rien et ne rend les noms que pour un lien valable ou un membre.
-- Lancer : npx supabase test db
begin;
select plan(46);

-- Données posées en superutilisateur. Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté). Ivan a une ligne en attente à l'ancienne avec le
-- rôle `principal`. Ana, Bob et Zoé n'ont aucun lien avec Rose.
insert into auth.users (id, email, raw_user_meta_data) values
  ('1b000000-0000-0000-0000-0000000000a1', 'paul-acc@example.test', '{"display_name":"Paul"}'),
  ('1b000000-0000-0000-0000-0000000000b2', 'mia-acc@example.test', '{"display_name":"Mia"}'),
  ('1b000000-0000-0000-0000-0000000000c3', 'ana-acc@example.test', '{"display_name":"Ana"}'),
  ('1b000000-0000-0000-0000-0000000000d4', 'bob-acc@example.test', '{"display_name":"Bob"}'),
  ('1b000000-0000-0000-0000-0000000000e5', 'ivan-acc@example.test', '{"display_name":"Ivan"}'),
  ('1b000000-0000-0000-0000-0000000000f6', 'zoe-acc@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('4b000000-0000-0000-0000-000000000001', 'Rose', '1b000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('4b000000-0000-0000-0000-000000000001', '1b000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('4b000000-0000-0000-0000-000000000001', '1b000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('4b000000-0000-0000-0000-000000000001', '1b000000-0000-0000-0000-0000000000e5', 'principal', null);

-- Jetons connus : la fonction ne vérifie pas leur forme, seule l'empreinte compte.
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by)
select '4b000000-0000-0000-0000-000000000001', t || '@example.test',
       sha256(convert_to('tok-' || t, 'UTF8')), '1b000000-0000-0000-0000-0000000000a1'
  from unnest(array['ana', 'ivan', 'expired', 'revoked', 'member']) as t;

update public.circle_invitations set expires_at = now() - interval '1 minute'
 where token_hash = sha256(convert_to('tok-expired', 'UTF8'));
update public.circle_invitations set revoked_at = now()
 where token_hash = sha256(convert_to('tok-revoked', 'UTF8'));

select has_function('public', 'accept_circle_invitation', array['text'],
  'la fonction accept_circle_invitation existe');
select has_function('public', 'circle_invitation_preview', array['text'],
  'la fonction circle_invitation_preview existe');

-- Supabase accorde par défaut l'exécution à anon : ces tests prouvent le retrait.
select ok(not has_function_privilege('anon', 'public.accept_circle_invitation(text)', 'execute'),
  'anon n''a pas le droit d''exécuter accept_circle_invitation');
select ok(not has_function_privilege('anon', 'public.circle_invitation_preview(text)', 'execute'),
  'anon n''a pas le droit d''exécuter circle_invitation_preview');

set local role anon;
select throws_ok($$select * from public.accept_circle_invitation('tok-ana')$$, '42501', null,
  'un visiteur non connecté ne rejoint pas de cercle');
select throws_ok($$select * from public.circle_invitation_preview('tok-ana')$$, '42501', null,
  'un visiteur non connecté ne voit pas l''aperçu');

-- Rôle authenticated sans compte : le refus vient des fonctions, pas du privilège.
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select * from public.accept_circle_invitation('tok-ana')$$, '42501',
  'sign in to join a circle', 'sans compte, accept_circle_invitation lève 42501');
select throws_ok($$select * from public.circle_invitation_preview('tok-ana')$$, '42501',
  'sign in to open an invitation', 'sans compte, circle_invitation_preview lève 42501');

-- Ana, invitée par le lien tok-ana.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-ana')),
  'valid|Rose|Paul', 'l''aperçu d''un lien valable rend les noms');
select is((select count(*)::int from public.care_recipients
            where id = '4b000000-0000-0000-0000-000000000001'),
  0, 'avant de rejoindre, Ana ne lit pas la fiche de Rose');
select ok(not public.shares_circle_with('1b000000-0000-0000-0000-0000000000a1'),
  'avant de rejoindre, Ana ne partage aucun cercle avec Paul');

select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-inconnu')),
  'unknown|-', 'un jeton inconnu rend unknown');
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation(encode(sha256(convert_to('tok-ana', 'UTF8')), 'hex'))),
  'unknown|-', 'l''empreinte passée à la place du jeton rend unknown');
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation(null)),
  'unknown|-', 'un jeton vide rend unknown, sans erreur');

reset role;
select is(
  (select accepted_at from public.circle_invitations
    where token_hash = sha256(convert_to('tok-ana', 'UTF8'))),
  null, 'l''aperçu et les jetons inconnus ne consomment pas l''invitation');
select is(
  (select count(*)::int from public.circle_members
    where profile_id = '1b000000-0000-0000-0000-0000000000c3'),
  0, 'un jeton inconnu ne crée aucune ligne');
set local role authenticated;

select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-ana')),
  'joined|4b000000-0000-0000-0000-000000000001', 'un jeton valable fait rejoindre le cercle');

reset role;
select is(
  (select role || '|' || (joined_at is not null)::text from public.circle_members
    where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
      and profile_id = '1b000000-0000-0000-0000-0000000000c3'),
  'membre|true', 'Ana rejoint en membre, avec joined_at rempli');
select is(
  (select (accepted_at is not null)::text || '|' || accepted_by::text from public.circle_invitations
    where token_hash = sha256(convert_to('tok-ana', 'UTF8'))),
  'true|1b000000-0000-0000-0000-0000000000c3', 'l''invitation est marquée acceptée par Ana');
set local role authenticated;

select is((select full_name from public.care_recipients
            where id = '4b000000-0000-0000-0000-000000000001'),
  'Rose', 'après avoir rejoint, Ana lit la fiche de Rose');
select ok(public.shares_circle_with('1b000000-0000-0000-0000-0000000000a1'),
  'après avoir rejoint, Ana partage le cercle de Paul');

select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-ana')),
  'already_member|4b000000-0000-0000-0000-000000000001', 'le même compte une seconde fois : already_member');
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-ana')),
  'already_member|Rose|Paul', 'l''aperçu d''un membre rend les noms');

-- Bob, avec le lien déjà utilisé par Ana.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-ana')),
  'used|-', 'un deuxième compte avec le même jeton : used');
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-ana')),
  'used|-|-', 'l''aperçu d''un lien utilisé ne rend aucun nom');

-- Zoé, avec des liens expiré, révoqué ou inconnu.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-expired')),
  'expired|-|-', 'l''aperçu d''un lien expiré ne rend aucun nom');
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-inconnu')),
  'unknown|-|-', 'l''aperçu d''un lien inconnu ne rend aucun nom');
select is((select count(*)::int from public.circle_invitation_preview('tok-inconnu')), 1,
  'l''aperçu d''un lien inconnu rend une ligne');
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-expired')),
  'expired|-', 'un jeton expiré rend expired');
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-revoked')),
  'revoked|-', 'un jeton révoqué rend revoked');
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-revoked')),
  'revoked|-|-', 'l''aperçu d''un lien révoqué ne rend aucun nom');

reset role;
select is(
  (select count(*)::int from public.circle_members
    where profile_id in ('1b000000-0000-0000-0000-0000000000d4', '1b000000-0000-0000-0000-0000000000f6')),
  0, 'un jeton utilisé, expiré ou révoqué ne crée aucune ligne');
select is(
  (select count(*)::int from public.circle_invitations
    where token_hash in (sha256(convert_to('tok-expired', 'UTF8')), sha256(convert_to('tok-revoked', 'UTF8')))
      and accepted_at is not null),
  0, 'un jeton expiré ou révoqué n''est pas consommé');
set local role authenticated;

-- Paul, créateur, puis Mia, membre, ouvrent le lien tok-member.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-member')),
  'already_member|4b000000-0000-0000-0000-000000000001', 'le créateur reçoit already_member');
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-member')),
  'already_member|4b000000-0000-0000-0000-000000000001', 'un membre qui a accepté reçoit already_member');

reset role;
select is(
  (select accepted_at from public.circle_invitations
    where token_hash = sha256(convert_to('tok-member', 'UTF8'))),
  null, 'already_member ne consomme pas le jeton');
select is(
  (select role from public.circle_members
    where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
      and profile_id = '1b000000-0000-0000-0000-0000000000a1'),
  'principal', 'le principal garde son rôle');
set local role authenticated;

-- Le jeton non consommé sert encore : Zoé l'utilise.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select is(
  (select status from public.accept_circle_invitation('tok-member')),
  'joined', 'un jeton laissé par already_member fait encore rejoindre le cercle');

-- Ivan, invité à l'ancienne avec le rôle principal, accepte tok-ivan.
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_name, '-')
     from public.circle_invitation_preview('tok-ivan')),
  'valid|Rose', 'une ligne en attente ne compte pas comme membre dans l''aperçu');
select is(
  (select status from public.accept_circle_invitation('tok-ivan')),
  'joined', 'une ligne en attente ne compte pas comme membre à l''acceptation');

reset role;
select is(
  (select count(*)::int from public.circle_members
    where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
      and profile_id = '1b000000-0000-0000-0000-0000000000e5'),
  1, 'l''ancienne ligne en attente est remplacée, pas doublée');
select is(
  (select role || '|' || (joined_at is not null)::text from public.circle_members
    where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
      and profile_id = '1b000000-0000-0000-0000-0000000000e5'),
  'membre|true', 'l''ancienne ligne principal devient une ligne membre qui a accepté');

-- L'aperçu, appelé plusieurs fois plus haut, n'a consommé que ce qui a été accepté.
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
      and accepted_at is not null),
  3, 'seules les trois invitations acceptées sont consommées');
select is(
  (select accepted_by::text from public.circle_invitations
    where token_hash = sha256(convert_to('tok-member', 'UTF8'))),
  '1b000000-0000-0000-0000-0000000000f6', 'tok-member est consommé par Zoé');

-- Ana quitte le cercle : son lien consommé ne la fait pas revenir.
delete from public.circle_members
 where care_recipient_id = '4b000000-0000-0000-0000-000000000001'
   and profile_id = '1b000000-0000-0000-0000-0000000000c3';
set local role authenticated;
set local request.jwt.claims = '{"sub":"1b000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(
  (select status || '|' || coalesce(care_recipient_id::text, '-')
     from public.accept_circle_invitation('tok-ana')),
  'used|-', 'qui a quitté le cercle ne revient pas avec son lien consommé');
select is(
  (select status || '|' || coalesce(care_recipient_name, '-') || '|' || coalesce(inviter_name, '-')
     from public.circle_invitation_preview('tok-ana')),
  'used|-|-', 'l''aperçu d''un lien consommé par qui a quitté le cercle ne rend aucun nom');

select * from finish();
rollback;
