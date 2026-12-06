-- Tests pgTAP des Messages du cercle (public.circle_messages et
-- list_circle_messages) : le cercle d'une personne aidée et son compte Aîné
-- lié lisent le fil ; seul un membre du cercle y écrit, en son nom ; personne
-- ne modifie ni ne supprime un message par l'API ; sans accès actif, plus rien.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(50);

-- Alice : aidante principale de Marcel (créatrice et rejointe).
-- Bob : membre du cercle de Marcel (rejoint).
-- Claire : invitée en attente sur Marcel (joined_at vide, aucun accès).
-- Marcel : compte Aîné lié à la fiche de Marcel.
-- Paul : compte extérieur, aidant principal de Simonne.
insert into auth.users (id, email, raw_user_meta_data) values
  ('19000000-0000-0000-0000-0000000000a1', 'alice-msg@example.test', '{"display_name":"Alice"}'),
  ('19000000-0000-0000-0000-0000000000b2', 'bob-msg@example.test', '{"display_name":"Bob"}'),
  ('19000000-0000-0000-0000-0000000000c3', 'claire-msg@example.test', '{"display_name":"Claire"}'),
  ('19000000-0000-0000-0000-0000000000d4', 'marcel-msg@example.test', '{"display_name":"Marcel"}'),
  ('19000000-0000-0000-0000-0000000000e5', 'paul-msg@example.test', '{"display_name":"Paul"}');

update public.profiles set full_name = 'Bob Durand', photo_path = '19000000-0000-0000-0000-0000000000b2/photo.jpg'
 where id = '19000000-0000-0000-0000-0000000000b2';

insert into public.care_recipients (id, full_name, account_id, created_by) values
  ('49000000-0000-0000-0000-000000000001', 'Marcel', '19000000-0000-0000-0000-0000000000d4', '19000000-0000-0000-0000-0000000000a1'),
  ('49000000-0000-0000-0000-000000000002', 'Simonne', null, '19000000-0000-0000-0000-0000000000e5');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('49000000-0000-0000-0000-000000000002', '19000000-0000-0000-0000-0000000000e5', 'principal', now());

-- Compte les messages lisibles sur une fiche, en direct et par la fonction.
create function pg_temp.visible(p uuid) returns bigint language sql as $$
  select count(*) from public.circle_messages where care_recipient_id = p
$$;
create function pg_temp.listed(p uuid) returns bigint language sql as $$
  select count(*) from public.list_circle_messages(p)
$$;

-- 1. Schéma, contraintes et privilèges.
select has_table('public', 'circle_messages', 'La table public.circle_messages existe');
select has_column('public', 'circle_messages', 'id', 'circle_messages a une colonne id');
select has_column('public', 'circle_messages', 'care_recipient_id', 'circle_messages a une colonne care_recipient_id');
select has_column('public', 'circle_messages', 'author_id', 'circle_messages a une colonne author_id');
select has_column('public', 'circle_messages', 'body', 'circle_messages a une colonne body');
select has_column('public', 'circle_messages', 'created_at', 'circle_messages a une colonne created_at');
select col_not_null('public', 'circle_messages', 'author_id', 'Un message a toujours un auteur, jamais « Simone »');
select fk_ok(
  'public', 'circle_messages', 'care_recipient_id',
  'public', 'care_recipients', 'id',
  'care_recipient_id référence public.care_recipients(id)'
);
select fk_ok(
  'public', 'circle_messages', 'author_id',
  'public', 'profiles', 'id',
  'author_id référence public.profiles(id)'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'circle_messages'),
  'La RLS est activée sur public.circle_messages'
);
select ok(not has_table_privilege('anon', 'public.circle_messages', 'SELECT'), 'anon ne lit pas circle_messages');
select ok(not has_table_privilege('authenticated', 'public.circle_messages', 'UPDATE'), 'authenticated ne modifie pas circle_messages');
select ok(not has_table_privilege('authenticated', 'public.circle_messages', 'DELETE'), 'authenticated ne supprime pas circle_messages');
select ok(
  not has_column_privilege('authenticated', 'public.circle_messages', 'author_id', 'INSERT'),
  'authenticated ne choisit pas l''auteur d''un message'
);
select ok(
  not has_column_privilege('authenticated', 'public.circle_messages', 'created_at', 'INSERT'),
  'authenticated ne choisit pas l''heure d''un message'
);
select ok(
  has_column_privilege('authenticated', 'public.circle_messages', 'body', 'INSERT'),
  'authenticated écrit le texte d''un message'
);
select ok(
  not has_function_privilege('anon', 'public.list_circle_messages(uuid, integer)', 'EXECUTE'),
  'anon n''appelle pas list_circle_messages'
);

-- 2. Le cercle écrit et lit.
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Papa, tu as aimé le jardin ?')$$,
  'Alice, aidante principale, écrit au cercle de Marcel'
);
select is(
  (select author_id from public.circle_messages where care_recipient_id = '49000000-0000-0000-0000-000000000001'),
  '19000000-0000-0000-0000-0000000000a1'::uuid,
  'Le message d''Alice est signé Alice'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Je l''emmène jeudi prochain aussi !')$$,
  'Bob, membre, écrit au cercle de Marcel'
);
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 2::bigint, 'Bob lit les deux messages du fil');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('49000000-0000-0000-0000-000000000001', '19000000-0000-0000-0000-0000000000a1', 'Au nom d''Alice')$$,
  '42501', null,
  'Bob ne signe pas un message au nom d''Alice'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', '   ')$$,
  '23514', null,
  'Un message vide est refusé'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', E'\n\t \n')$$,
  '23514', null,
  'Un message fait de retours à la ligne et de tabulations est refusé'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', U&'\00A0\202F')$$,
  '23514', null,
  'Un message fait d''espaces insécables est refusé'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', repeat('a', 2001))$$,
  '23514', null,
  'Un message de plus de 2000 caractères est refusé'
);
select throws_ok(
  $$update public.circle_messages set body = 'Modifié' where care_recipient_id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Bob ne modifie aucun message'
);
select throws_ok(
  $$delete from public.circle_messages where care_recipient_id = '49000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Bob ne supprime aucun message'
);

-- Le message d'Alice date d'une minute plus tôt : l'ordre du fil se vérifie.
reset role;
update public.circle_messages set created_at = now() - interval '1 minute'
 where author_id = '19000000-0000-0000-0000-0000000000a1';
set local role authenticated;
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 3. La fonction de lecture rend le nom de l'auteur, du plus récent au plus ancien.
select is(pg_temp.listed('49000000-0000-0000-0000-000000000001'), 2::bigint, 'Bob liste les deux messages');
select results_eq(
  $$select author_display_name, author_full_name, author_photo_path, body
      from public.list_circle_messages('49000000-0000-0000-0000-000000000001')$$,
  $$values ('Bob'::text, 'Bob Durand'::text, '19000000-0000-0000-0000-0000000000b2/photo.jpg'::text, 'Je l''emmène jeudi prochain aussi !'::text),
           ('Alice'::text, null::text, null::text, 'Papa, tu as aimé le jardin ?'::text)$$,
  'Le fil rend pseudo, nom complet et photo de chaque auteur, le plus récent d''abord'
);
select is(
  (select count(*) from public.list_circle_messages('49000000-0000-0000-0000-000000000001', 1)),
  1::bigint,
  'La fonction respecte la limite demandée'
);

-- 4. Le compte Aîné lié lit, sans écrire.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 2::bigint, 'Marcel lit le fil de son cercle');
select is(
  (select array_agg(author_display_name order by author_display_name)
     from public.list_circle_messages('49000000-0000-0000-0000-000000000001')),
  array['Alice', 'Bob'],
  'Marcel voit qui a écrit chaque message'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Bonjour')$$,
  '42501', null,
  'Marcel n''écrit pas au fil (version 1 : texte des aidants seulement)'
);

-- 5. Ni l'invitée en attente, ni un compte extérieur.
set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Claire, en attente, ne lit pas le fil');
select is(pg_temp.listed('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Claire, en attente, ne liste rien');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Coucou')$$,
  '42501', null,
  'Claire, en attente, n''écrit pas au fil'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Paul ne lit pas le fil de Marcel');
select is(pg_temp.listed('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Paul ne liste pas le fil de Marcel');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Intrus')$$,
  '42501', null,
  'Paul n''écrit pas au fil de Marcel'
);
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000002', 'Bonjour maman')$$,
  'Paul écrit au fil de Simonne'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000002'), 0::bigint, 'Alice ne lit pas le fil de Simonne');

reset role;
set local role anon;
select throws_ok(
  $$select count(*) from public.circle_messages$$,
  '42501', null,
  'anon ne lit pas les messages'
);

-- 6. Bob quitte le cercle : il perd le fil, son nom reste sur ses messages.
reset role;
delete from public.circle_members
 where care_recipient_id = '49000000-0000-0000-0000-000000000001'
   and profile_id = '19000000-0000-0000-0000-0000000000b2';
set local role authenticated;

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Bob, sorti du cercle, ne lit plus le fil');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Encore moi')$$,
  '42501', null,
  'Bob, sorti du cercle, n''écrit plus'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select author_display_name from public.list_circle_messages('49000000-0000-0000-0000-000000000001')
    where author_id = '19000000-0000-0000-0000-0000000000b2'),
  'Bob',
  'Alice voit toujours le nom de Bob sur son ancien message'
);

-- 7. Sans accès actif, le cercle et le compte Aîné ne lisent ni n'écrivent plus.
reset role;
update public.subscriptions set trial_ends_at = now() - interval '1 second'
 where care_recipient_id = '49000000-0000-0000-0000-000000000001';
set local role authenticated;

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Essai fini : Alice ne lit plus le fil');
select is(pg_temp.listed('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Essai fini : Alice ne liste plus rien');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49000000-0000-0000-0000-000000000001', 'Toujours là ?')$$,
  '42501', null,
  'Essai fini : Alice n''écrit plus'
);

set local request.jwt.claims = '{"sub":"19000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(pg_temp.visible('49000000-0000-0000-0000-000000000001'), 0::bigint, 'Essai fini : Marcel ne lit plus le fil');

select * from finish();
rollback;
