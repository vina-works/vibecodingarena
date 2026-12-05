-- Tests de sécurité de public.profiles : la base doit refuser même si le front se trompe.
-- Lancer : npx supabase test db
begin;
select plan(13);

-- Trois comptes : alice et bob (rôle user), carol (sera admin).
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'alice@example.test', '{"display_name":"Alice"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'bob@example.test', '{}'),
  ('00000000-0000-0000-0000-0000000000c3', 'carol@example.test', '{}');

update public.profiles set role = 'admin'
  where id = '00000000-0000-0000-0000-0000000000c3';

-- Le déclencheur crée le profil, avec le rôle par défaut.
select is(
  (select role::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'),
  'user',
  'un nouveau compte reçoit le rôle user'
);
select is(
  (select display_name from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'),
  'Alice',
  'le pseudo des métadonnées d''inscription est copié dans le profil'
);

-- Visiteur non connecté : aucun accès.
set local role anon;
select throws_ok(
  $$select * from public.profiles$$,
  '42501', null,
  'un visiteur non connecté ne lit aucun profil'
);

-- Alice, utilisateur normal.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.profiles),
  1,
  'un utilisateur ne voit que son propre profil, quelles que soient les autres lignes de la table'
);
select is(
  (select count(*)::int from public.profiles where id = '00000000-0000-0000-0000-0000000000b2'),
  0,
  'un utilisateur ne voit pas le profil d''un autre'
);

select lives_ok(
  $$update public.profiles set display_name = 'Alice 2' where id = '00000000-0000-0000-0000-0000000000a1'$$,
  'un utilisateur peut changer son pseudo'
);
select throws_ok(
  $$update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000a1'$$,
  '42501', null,
  'un utilisateur ne peut pas se donner le rôle admin'
);
select throws_ok(
  $$update public.profiles set email = 'autre@example.test' where id = '00000000-0000-0000-0000-0000000000a1'$$,
  '42501', null,
  'un utilisateur ne peut pas modifier son e-mail de profil'
);
select throws_ok(
  $$select public.set_user_role('00000000-0000-0000-0000-0000000000b2', 'admin')$$,
  '42501', 'forbidden',
  'un non-admin ne peut pas appeler set_user_role'
);

-- Carol, admin.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select cmp_ok(
  (select count(*)::int from public.profiles),
  '>=', 3,
  'un admin voit tous les profils'
);
select is(
  (select count(*)::int from public.profiles
    where id in ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b2')),
  2,
  'un admin voit les profils des autres utilisateurs'
);
select lives_ok(
  $$select public.set_user_role('00000000-0000-0000-0000-0000000000b2', 'moderator')$$,
  'un admin peut changer le rôle d''un autre'
);
select throws_ok(
  $$select public.set_user_role('00000000-0000-0000-0000-0000000000c3', 'user')$$,
  '42501', 'cannot change your own role',
  'un admin ne peut pas changer son propre rôle'
);

select * from finish();
rollback;
