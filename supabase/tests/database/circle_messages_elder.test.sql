-- Tests pgTAP du compte Aîné dans les Messages du cercle, et des messages
-- entre aidants (circle_messages.caregivers_only), tranchés par Antoine le
-- 6 décembre : le compte Aîné lié écrit au fil de sa personne aidée, en son nom ;
-- un message entre aidants ne se lit ni ne s'écrit jamais par le compte Aîné.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(30);

-- Alice : aidante principale de Marcel. Bob : membre du cercle de Marcel.
-- Marcel : compte Aîné lié à la fiche de Marcel, sans pseudo ni nom complet,
-- comme un compte créé par create-elder-account.
-- Paul : aidant principal de Simonne, hors du cercle de Marcel.
insert into auth.users (id, email, raw_user_meta_data) values
  ('19100000-0000-0000-0000-0000000000a1', 'alice-eld@example.test', '{"display_name":"Alice"}'),
  ('19100000-0000-0000-0000-0000000000b2', 'bob-eld@example.test', '{"display_name":"Bob"}'),
  ('19100000-0000-0000-0000-0000000000d4', 'marcel-eld@example.test', '{}'),
  ('19100000-0000-0000-0000-0000000000e5', 'paul-eld@example.test', '{"display_name":"Paul"}');

insert into public.care_recipients (id, full_name, account_id, created_by) values
  ('49100000-0000-0000-0000-000000000001', 'Marcel Petit', '19100000-0000-0000-0000-0000000000d4', '19100000-0000-0000-0000-0000000000a1'),
  ('49100000-0000-0000-0000-000000000002', 'Simonne', null, '19100000-0000-0000-0000-0000000000e5');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49100000-0000-0000-0000-000000000001', '19100000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('49100000-0000-0000-0000-000000000001', '19100000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('49100000-0000-0000-0000-000000000002', '19100000-0000-0000-0000-0000000000e5', 'principal', now());

create function pg_temp.visible(p uuid) returns bigint language sql as $$
  select count(*) from public.circle_messages where care_recipient_id = p
$$;
create function pg_temp.listed(p uuid) returns bigint language sql as $$
  select count(*) from public.list_circle_messages(p)
$$;

-- 1. La colonne des messages entre aidants.
select has_column('public', 'circle_messages', 'caregivers_only', 'circle_messages a une colonne caregivers_only');
select col_not_null('public', 'circle_messages', 'caregivers_only', 'caregivers_only n''est jamais vide');
select col_default_is('public', 'circle_messages', 'caregivers_only', 'false', 'Un message est pour tout le fil par défaut');
select ok(
  has_column_privilege('authenticated', 'public.circle_messages', 'caregivers_only', 'INSERT'),
  'authenticated choisit si un message est entre aidants'
);

-- 2. Le compte Aîné écrit au fil de sa personne aidée, en son nom.
set local role authenticated;
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49100000-0000-0000-0000-000000000001', 'Merci pour les tulipes !')$$,
  'Marcel, compte Aîné, écrit au fil de son cercle'
);
select is(
  (select author_id from public.circle_messages where care_recipient_id = '49100000-0000-0000-0000-000000000001'),
  '19100000-0000-0000-0000-0000000000d4'::uuid,
  'Le message de Marcel est signé Marcel'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, author_id, body)
    values ('49100000-0000-0000-0000-000000000001', '19100000-0000-0000-0000-0000000000a1', 'Au nom d''Alice')$$,
  '42501', null,
  'Marcel ne signe pas un message au nom d''Alice'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49100000-0000-0000-0000-000000000002', 'Bonjour Simonne')$$,
  '42501', null,
  'Marcel n''écrit pas au fil d''une autre personne aidée'
);
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body, caregivers_only)
    values ('49100000-0000-0000-0000-000000000001', 'Entre nous', true)$$,
  '42501', null,
  'Marcel n''écrit pas de message entre aidants'
);
select throws_ok(
  $$update public.circle_messages set body = 'Modifié' where care_recipient_id = '49100000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Marcel ne modifie pas son message'
);
select throws_ok(
  $$delete from public.circle_messages where care_recipient_id = '49100000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Marcel ne supprime pas son message'
);

-- 3. Le cercle écrit entre aidants ; Paul, hors du cercle, ne le peut pas.
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok(
  $$insert into public.circle_messages (care_recipient_id, body, caregivers_only)
    values ('49100000-0000-0000-0000-000000000001', 'Papa a l''air fatigué, on en parle ?', true)$$,
  'Alice écrit un message entre aidants'
);
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body, caregivers_only)
    values ('49100000-0000-0000-0000-000000000001', 'Intrus', true)$$,
  '42501', null,
  'Paul n''écrit pas entre aidants au cercle de Marcel'
);

-- Le message de Marcel date d'une minute plus tôt : l'ordre du fil se vérifie.
reset role;
update public.circle_messages set created_at = now() - interval '1 minute'
 where author_id = '19100000-0000-0000-0000-0000000000d4';
set local role authenticated;

-- 4. Le cercle lit tout, avec le drapeau ; le nom de Marcel vient de sa fiche.
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(pg_temp.visible('49100000-0000-0000-0000-000000000001'), 2::bigint, 'Bob lit les deux messages');
select is(pg_temp.listed('49100000-0000-0000-0000-000000000001'), 2::bigint, 'Bob liste les deux messages');
select results_eq(
  $$select author_display_name, author_full_name, caregivers_only, body
      from public.list_circle_messages('49100000-0000-0000-0000-000000000001')$$,
  $$values ('Alice'::text, null::text, true, 'Papa a l''air fatigué, on en parle ?'::text),
           (null::text, 'Marcel Petit'::text, false, 'Merci pour les tulipes !'::text)$$,
  'Le fil rend le drapeau entre aidants, et le nom de la fiche pour le compte Aîné sans nom'
);

-- 5. Le compte Aîné ne lit jamais un message entre aidants.
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(pg_temp.visible('49100000-0000-0000-0000-000000000001'), 1::bigint, 'Marcel ne lit pas le message entre aidants');
select is(pg_temp.listed('49100000-0000-0000-0000-000000000001'), 1::bigint, 'Marcel ne le liste pas non plus');
select is(
  (select body from public.list_circle_messages('49100000-0000-0000-0000-000000000001')),
  'Merci pour les tulipes !',
  'Marcel liste son propre message'
);
select is(
  (select count(*) from public.circle_messages where caregivers_only),
  0::bigint,
  'Marcel ne voit aucun message entre aidants, même en filtrant dessus'
);

-- 6. Le pseudo du compte Aîné passe avant le nom de la fiche, s'il en a un.
reset role;
update public.profiles set display_name = 'Papy' where id = '19100000-0000-0000-0000-0000000000d4';
set local role authenticated;
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select author_display_name from public.list_circle_messages('49100000-0000-0000-0000-000000000001')
    where author_id = '19100000-0000-0000-0000-0000000000d4'),
  'Papy',
  'Le pseudo du compte Aîné est rendu tel quel'
);

-- 7. Un compte Aîné détaché de la fiche ne lit ni n'écrit plus.
reset role;
update public.care_recipients set account_id = null where id = '49100000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(pg_temp.visible('49100000-0000-0000-0000-000000000001'), 0::bigint, 'Marcel détaché ne lit plus le fil');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49100000-0000-0000-0000-000000000001', 'Encore moi')$$,
  '42501', null,
  'Marcel détaché n''écrit plus'
);
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  (select author_full_name from public.list_circle_messages('49100000-0000-0000-0000-000000000001')
    where author_id = '19100000-0000-0000-0000-0000000000d4'),
  null,
  'Un compte détaché ne prend plus le nom de la fiche'
);
reset role;
update public.care_recipients set account_id = '19100000-0000-0000-0000-0000000000d4'
 where id = '49100000-0000-0000-0000-000000000001';

-- 8. Le compte Aîné reste exclu des messages entre aidants, même s'il est aussi membre du cercle.
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('49100000-0000-0000-0000-000000000001', '19100000-0000-0000-0000-0000000000d4', 'membre', now());
set local role authenticated;
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is(pg_temp.visible('49100000-0000-0000-0000-000000000001'), 1::bigint,
  'Le compte Aîné lié aussi membre ne lit pas les messages entre aidants');
select is(pg_temp.listed('49100000-0000-0000-0000-000000000001'), 1::bigint,
  'Le compte Aîné lié aussi membre ne liste pas les messages entre aidants');
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body, caregivers_only)
    values ('49100000-0000-0000-0000-000000000001', 'Message réservé aux aidants', true)$$,
  '42501', null,
  'Le compte Aîné lié aussi membre ne publie pas de message entre aidants'
);
reset role;

-- 9. Sans accès actif, le compte Aîné ne lit ni n'écrit plus (même porte que le cercle, #260).
update public.subscriptions set trial_ends_at = now() - interval '1 second'
 where care_recipient_id = '49100000-0000-0000-0000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"19100000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$insert into public.circle_messages (care_recipient_id, body)
    values ('49100000-0000-0000-0000-000000000001', 'Il y a quelqu''un ?')$$,
  '42501', null,
  'Essai fini : Marcel n''écrit plus'
);
select is(pg_temp.visible('49100000-0000-0000-0000-000000000001'), 0::bigint, 'Essai fini : Marcel ne lit plus');
select is(pg_temp.listed('49100000-0000-0000-0000-000000000001'), 0::bigint, 'Essai fini : Marcel ne liste plus rien');

select * from finish();
rollback;
