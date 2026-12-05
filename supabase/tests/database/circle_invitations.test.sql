-- Tests pgTAP des invitations au cercle (migration
-- 20261206090000_circle_invitations.sql, #13) : seul l'aidant principal invite
-- et révoque, le jeton n'est jamais lisible, le cercle qui a accepté lit.
-- Lancer : npx supabase test db
begin;
select plan(35);

-- Données posées en superutilisateur. Paul a créé Rose et en est le principal,
-- Léa est principal (a accepté), Mia est membre (a accepté), Ivan est invité à
-- l'ancienne (n'a pas accepté). Zoé n'est pas dans le cercle de Rose : elle a
-- créé Jean.
insert into auth.users (id, email, raw_user_meta_data) values
  ('19000000-0000-0000-0000-0000000000a1', 'paul-inv@example.test', '{"display_name":"Paul"}'),
  ('19000000-0000-0000-0000-0000000000e5', 'lea-inv@example.test', '{"display_name":"Léa"}'),
  ('19000000-0000-0000-0000-0000000000b2', 'mia-inv@example.test', '{"display_name":"Mia"}'),
  ('19000000-0000-0000-0000-0000000000c3', 'ivan-inv@example.test', '{"display_name":"Ivan"}'),
  ('19000000-0000-0000-0000-0000000000d4', 'zoe-inv@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('49000000-0000-0000-0000-000000000001', 'Rose', '19000000-0000-0000-0000-0000000000a1'),
  ('49000000-0000-0000-0000-000000000002', 'Jean', '19000000-0000-0000-0000-0000000000d4');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000e5', 'principal', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('49000000-0000-0000-0000-000000000002', '19000000-0000-0000-0000-0000000000d4', 'principal', now());

-- Garde les jetons rendus par create_circle_invitation, sous une étiquette.
create temp table created_invitations (label text, id uuid, token text, expires_at timestamptz);
grant all on created_invitations to authenticated;

-- Visiteur non connecté.
set local role anon;

select throws_ok($$select * from public.circle_invitations$$, '42501', null,
  'un visiteur non connecté ne lit aucune invitation');
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'a@example.test')$$,
  '42501', null, 'un visiteur non connecté ne crée pas d''invitation');
select throws_ok($$select public.revoke_circle_invitation(gen_random_uuid())$$, '42501', null,
  'un visiteur non connecté ne révoque pas d''invitation');
select throws_ok($$select public.is_joined_in_circle('49000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'un visiteur non connecté n''appelle pas is_joined_in_circle');

-- Paul, créateur et principal.
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by)
    values ('49000000-0000-0000-0000-000000000001', 'x@example.test', '\x00',
            '19000000-0000-0000-0000-0000000000a1')$$,
  '42501', null, 'personne n''insère directement une invitation');
select throws_ok(
  $$update public.circle_invitations set revoked_at = now()
     where care_recipient_id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'personne ne modifie directement une invitation');
select throws_ok(
  $$delete from public.circle_invitations
     where care_recipient_id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'personne ne supprime directement une invitation');
select throws_ok($$select token_hash from public.circle_invitations$$, '42501', null,
  'token_hash n''est pas lisible par un compte connecté');

select lives_ok(
  $$insert into created_invitations
    select 'alice-1', * from public.create_circle_invitation(
      '49000000-0000-0000-0000-000000000001', '  Alice@Example.TEST ')$$,
  'le principal crée une invitation');
select matches((select token from created_invitations where label = 'alice-1'),
  '^[A-Za-z0-9_-]{43}$', 'le jeton fait 43 caractères base64url');
select ok(
  abs(extract(epoch from (select expires_at from created_invitations where label = 'alice-1')
                         - (now() + interval '7 days'))) < 60,
  'l''invitation expire dans 7 jours');
select is(
  (select ci.email from public.circle_invitations ci
     join created_invitations c on c.id = ci.id where c.label = 'alice-1'),
  'alice@example.test', 'l''adresse est mise en minuscules et sans espaces');

reset role;
select is(
  (select ci.token_hash from public.circle_invitations ci
     join created_invitations c on c.id = ci.id where c.label = 'alice-1'),
  (select sha256(convert_to(token, 'UTF8')) from created_invitations where label = 'alice-1'),
  'seule l''empreinte sha256 du jeton est stockée');
set local role authenticated;

select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'pas-une-adresse')$$,
  '22023', 'invalid email address', 'une adresse sans @ est refusée');
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'ali ce@example.test')$$,
  '22023', 'invalid email address', 'une adresse avec une espace est refusée');

select lives_ok(
  $$insert into created_invitations
    select 'alice-2', * from public.create_circle_invitation(
      '49000000-0000-0000-0000-000000000001', 'alice@example.test')$$,
  'le principal invite de nouveau la même adresse');
select ok(
  (select ci.revoked_at is not null from public.circle_invitations ci
     join created_invitations c on c.id = ci.id where c.label = 'alice-1'),
  'inviter de nouveau la même adresse révoque la précédente');
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '49000000-0000-0000-0000-000000000001'
      and email = 'alice@example.test' and revoked_at is null),
  1, 'une seule invitation reste en attente pour cette adresse');

-- Mia, membre qui a accepté.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'bob@example.test')$$,
  '42501', 'only the principal caregiver can manage invitations',
  'un simple membre ne crée pas d''invitation');

-- Ivan, invité qui n'a pas accepté.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'bob@example.test')$$,
  '42501', 'only the principal caregiver can manage invitations',
  'un invité non accepté ne crée pas d''invitation');
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '49000000-0000-0000-0000-000000000001'),
  0, 'un invité non accepté ne lit aucune invitation');

-- Zoé, hors du cercle de Rose.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'bob@example.test')$$,
  '42501', 'only the principal caregiver can manage invitations',
  'un compte hors du cercle ne crée pas d''invitation');
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '49000000-0000-0000-0000-000000000001'),
  0, 'un compte hors du cercle ne lit aucune invitation');

-- Léa, principal qui n'a pas créé Rose.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select lives_ok(
  $$insert into created_invitations
    select 'bob', * from public.create_circle_invitation(
      '49000000-0000-0000-0000-000000000001', 'bob@example.test')$$,
  'un principal qui a accepté crée une invitation');

-- Mia lit les invitations et ne révoque pas.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations
    where care_recipient_id = '49000000-0000-0000-0000-000000000001'),
  3, 'un membre qui a accepté lit les invitations du cercle');
select throws_ok(
  format('select public.revoke_circle_invitation(%L)',
         (select id from created_invitations where label = 'bob')),
  '42501', 'only the principal caregiver can manage invitations',
  'un simple membre ne révoque pas d''invitation');

-- Paul révoque.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  format('select public.revoke_circle_invitation(%L)',
         (select id from created_invitations where label = 'bob')),
  'le principal révoque une invitation');
select ok(
  (select ci.revoked_at is not null from public.circle_invitations ci
     join created_invitations c on c.id = ci.id where c.label = 'bob'),
  'l''invitation est révoquée');
select lives_ok(
  format('select public.revoke_circle_invitation(%L)',
         (select id from created_invitations where label = 'bob')),
  'révoquer une invitation déjà révoquée ne fait rien');
select throws_ok($$select public.revoke_circle_invitation(gen_random_uuid())$$,
  'P0002', 'invitation not found', 'une invitation inconnue est introuvable');

-- Ivan accepte la seconde invitation d'Alice (posé en superutilisateur).
reset role;
update public.circle_invitations
   set accepted_at = now(), accepted_by = '19000000-0000-0000-0000-0000000000c3'
 where id = (select id from created_invitations where label = 'alice-2');
set local role authenticated;
select throws_ok(
  format('select public.revoke_circle_invitation(%L)',
         (select id from created_invitations where label = 'alice-2')),
  '55000', 'invitation already accepted', 'une invitation acceptée ne se révoque pas');

-- Plafonds. Jean a 19 invitations en attente de Zoé, vieilles de 2 heures : seul
-- le plafond du cercle peut jouer. Paul en a créé 2 dans l'heure, plus 7 posées
-- ici : seul le plafond de l'heure peut jouer.
reset role;
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by, created_at)
select '49000000-0000-0000-0000-000000000002', 'jean-' || g || '@example.test',
       sha256(convert_to('jean-' || g, 'UTF8')), '19000000-0000-0000-0000-0000000000d4',
       now() - interval '2 hours'
  from generate_series(1, 19) g;
insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by)
select '49000000-0000-0000-0000-000000000001', 'rose-' || g || '@example.test',
       sha256(convert_to('rose-' || g, 'UTF8')), '19000000-0000-0000-0000-0000000000a1'
  from generate_series(1, 7) g;
set local role authenticated;

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select lives_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000002', 'jean-20@example.test')$$,
  'la 20e invitation en attente du cercle passe');
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000002', 'jean-21@example.test')$$,
  '54000', 'too many pending invitations in this circle',
  'la 21e invitation en attente du cercle est refusée');

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'rose-8@example.test')$$,
  'la 10e invitation de l''heure passe');
select throws_ok(
  $$select public.create_circle_invitation('49000000-0000-0000-0000-000000000001', 'rose-9@example.test')$$,
  '54000', 'too many invitations this hour',
  'la 11e invitation de l''heure est refusée');

select * from finish();
rollback;
