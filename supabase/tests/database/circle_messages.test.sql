-- Tests pgTAP de la table circle_messages (migration
-- 20261207130000_circle_messages.sql, #401) : seuls les membres du cercle qui
-- ont accepté lisent et écrivent le fil, chacun en son propre nom, sans
-- modifier ni supprimer un message.
-- Lancer : npx supabase test db
begin;
select plan(13);

-- Données posées en superutilisateur. Paul a créé Rose et en est le principal,
-- Mia est membre (a accepté), Ivan est invité (n'a pas accepté), Zoé n'a aucun
-- lien avec Rose.
insert into auth.users (id, email, raw_user_meta_data) values
  ('40100000-0000-0000-0000-0000000000a1', 'paul-fil@example.test', '{"display_name":"Paul"}'),
  ('40100000-0000-0000-0000-0000000000b2', 'mia-fil@example.test', '{"display_name":"Mia"}'),
  ('40100000-0000-0000-0000-0000000000c3', 'ivan-fil@example.test', '{"display_name":"Ivan"}'),
  ('40100000-0000-0000-0000-0000000000d4', 'zoe-fil@example.test', '{"display_name":"Zoé"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('44010000-0000-0000-0000-000000000001', 'Rose', '40100000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000c3', 'membre', null);

insert into public.circle_messages (id, care_recipient_id, author_id, body) values
  ('94010000-0000-0000-0000-000000000001', '44010000-0000-0000-0000-000000000001',
   '40100000-0000-0000-0000-0000000000a1', 'Il a planté les tulipes.');

-- 1. Mia, membre, lit le fil et écrit en son nom.
set local role authenticated;
set local request.jwt.claims = '{"sub":"40100000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is((select count(*)::int from public.circle_messages
            where care_recipient_id = '44010000-0000-0000-0000-000000000001'),
  1, 'un membre lit le fil de son cercle');
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000b2', 'Super.')$$,
  'un membre écrit en son nom');

-- 2. Mia n'écrit pas au nom de Paul.
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000a1', 'Faux.')$$,
  '42501', null, 'un membre n''écrit pas au nom d''un autre');

-- 3. Un message vide ou fait d''espaces est refusé.
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000b2', '   ')$$,
  '23514', null, 'un message vide est refusé');

-- 4. Un message ne se modifie pas et ne se supprime pas.
select throws_ok(
  $$update public.circle_messages set body = 'Modifié'
     where id = '94010000-0000-0000-0000-000000000001'$$,
  '42501', null, 'un message ne se modifie pas');
select throws_ok(
  $$delete from public.circle_messages
     where id = '94010000-0000-0000-0000-000000000001'$$,
  '42501', null, 'un message ne se supprime pas');
reset role;
select is((select body from public.circle_messages
            where id = '94010000-0000-0000-0000-000000000001'),
  'Il a planté les tulipes.', 'le message d''origine est intact');

-- 5. Ivan, invité qui n''a pas accepté, ne lit ni n''écrit.
set local role authenticated;
set local request.jwt.claims = '{"sub":"40100000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is((select count(*)::int from public.circle_messages), 0,
  'un invité qui n''a pas accepté ne lit rien');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000c3', 'Coucou')$$,
  '42501', null, 'un invité qui n''a pas accepté n''écrit pas');

-- 6. Zoé, hors du cercle, ne lit ni n''écrit.
set local request.jwt.claims = '{"sub":"40100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is((select count(*)::int from public.circle_messages), 0,
  'une personne hors du cercle ne lit rien');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('44010000-0000-0000-0000-000000000001', '40100000-0000-0000-0000-0000000000d4', 'Coucou')$$,
  '42501', null, 'une personne hors du cercle n''écrit pas');

-- 7. L''anonyme ne lit rien.
reset role;
set local role anon;
select throws_ok($$select count(*) from public.circle_messages$$,
  '42501', null, 'l''anonyme n''a aucun droit sur le fil');

-- 8. Les messages envoyés sont bien en base : 2 en tout.
reset role;
select is((select count(*)::int from public.circle_messages), 2,
  'seuls les deux messages valides existent');

select * from finish();
rollback;
