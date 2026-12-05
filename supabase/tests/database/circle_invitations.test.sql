-- Tests pgTAP des invitations par e-mail (migration
-- 20261205250000_circle_invitations.sql, #13) : seul un membre qui a accepté
-- invite, le jeton ne se lit jamais, et l'acceptation rattache l'invité au
-- cercle une seule fois, avec la bonne adresse.
-- Lancer : npx supabase test db
begin;
select plan(20);

-- Paul a créé Rose. Mia est membre (a accepté), Ivan est invité sans avoir
-- accepté, Zoé n'est dans aucun cercle. Léa et Tom n'ont aucun lien avec Rose :
-- ce sont les adresses qu'on invite.
insert into auth.users (id, email, raw_user_meta_data) values
  ('14000000-0000-0000-0000-0000000000a1', 'paul-inv@example.test', '{"display_name":"Paul"}'),
  ('14000000-0000-0000-0000-0000000000b2', 'mia-inv@example.test', '{"display_name":"Mia"}'),
  ('14000000-0000-0000-0000-0000000000c3', 'ivan-inv@example.test', '{"display_name":"Ivan"}'),
  ('14000000-0000-0000-0000-0000000000d4', 'zoe-inv@example.test', '{"display_name":"Zoé"}'),
  ('14000000-0000-0000-0000-0000000000e5', 'lea-inv@example.test', '{"display_name":"Léa"}'),
  ('14000000-0000-0000-0000-0000000000f6', 'tom-inv@example.test', '{"display_name":"Tom"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('44000000-0000-0000-0000-000000000001', 'Rose', '14000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000c3', 'membre', null),
  -- Tom a déjà une ligne en attente (ancienne invitation dans l'app).
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000f6', 'membre', null);

create temporary table jetons (who text primary key, token text);
grant all on jetons to authenticated;

set local role authenticated;

-- 1. Zoé, hors du cercle, n'invite pas.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test')$$,
  '42501', 'only a circle member can invite',
  'un compte hors du cercle n''invite pas'
);

-- 2. Ivan, invité qui n'a pas accepté, n'invite pas.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test')$$,
  '42501', 'only a circle member can invite',
  'un invité qui n''a pas accepté n''invite pas'
);

-- 3. Ivan ne lit pas les invitations du cercle.
select is_empty(
  $$select id from public.circle_invitations$$,
  'un invité qui n''a pas accepté ne lit pas les invitations'
);

-- Mia, membre qui a accepté.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

-- 4. Une adresse mal formée est refusée.
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'pas-une-adresse')$$,
  '22023', 'invalid email',
  'une adresse mal formée est refusée'
);

-- 5. Un membre qui a déjà accepté n'est pas réinvité.
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'PAUL-inv@example.test')$$,
  '23505', 'already a circle member',
  'on n''invite pas quelqu''un qui est déjà membre'
);

-- 6. Mia invite Léa : l'adresse est rangée en minuscules, sans espaces.
insert into jetons
  select 'lea-ancien', token
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', '  Lea-INV@example.test ');
select results_eq(
  $$select email, role, invited_by::text from public.circle_invitations$$,
  $$values ('lea-inv@example.test', 'membre', '14000000-0000-0000-0000-0000000000b2')$$,
  'un membre qui a accepté invite, adresse normalisée, rôle membre'
);

-- 7. Renvoyer l'invitation remplace l'ancienne : un seul lien vaut.
insert into jetons
  select 'lea', token
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test');
select is(
  (select count(*)::int from public.circle_invitations where revoked_at is null),
  1,
  'renvoyer une invitation retire la précédente'
);

insert into jetons
  select 'tom', token
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'tom-inv@example.test');

-- 8. Le hash du jeton ne se lit pas par l'API.
select throws_ok(
  $$select token_hash from public.circle_invitations$$,
  '42501', null,
  'le hash du jeton ne se lit pas'
);

-- 9. Personne n'écrit directement dans la table.
select throws_ok(
  $$insert into public.circle_invitations (care_recipient_id, email, token_hash)
    values ('44000000-0000-0000-0000-000000000001', 'x@example.test', '\x00')$$,
  '42501', null,
  'on ne crée une invitation que par la fonction'
);

-- 10. Zoé ne lit pas les invitations du cercle de Rose.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select id from public.circle_invitations$$,
  'un compte hors du cercle ne lit pas les invitations'
);

-- 11. Zoé n'accepte pas l'invitation de Léa, même avec le jeton.
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'lea')),
  '42501', 'invitation for another email',
  'un lien transféré ne fait pas entrer un autre compte'
);

-- Léa, l'invitée.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

-- 12. Un jeton inconnu est refusé.
select throws_ok(
  $$select public.accept_circle_invitation('inconnu')$$,
  'P0002', 'invitation not found',
  'un jeton inconnu est refusé'
);

-- 13. L'ancien lien, remplacé, ne marche plus.
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'lea-ancien')),
  'P0002', 'invitation not found',
  'un lien remplacé ne marche plus'
);

-- 14. Léa accepte : elle entre dans le cercle de Rose, acceptée.
select is(
  public.accept_circle_invitation((select token from jetons where who = 'lea')),
  '44000000-0000-0000-0000-000000000001'::uuid,
  'l''acceptation rend la personne aidée'
);
select results_eq(
  $$select role, joined_at is not null from public.circle_members
     where profile_id = '14000000-0000-0000-0000-0000000000e5'$$,
  $$values ('membre', true)$$,
  'l''invitée devient membre du cercle, acceptée'
);

-- 15. Le jeton ne sert qu'une fois.
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'lea')),
  'P0002', 'invitation not found',
  'un jeton déjà utilisé est refusé'
);

-- 16. Tom, qui avait une ligne en attente, accepte : sa ligne passe acceptée.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000f6","role":"authenticated"}';
select lives_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'tom')),
  'un invité qui avait déjà une ligne en attente accepte'
);
select results_eq(
  $$select count(*)::int, bool_and(joined_at is not null) from public.circle_members
     where profile_id = '14000000-0000-0000-0000-0000000000f6'$$,
  $$values (1, true)$$,
  'sa ligne en attente passe acceptée, sans doublon'
);

-- 17. Une invitation expirée est refusée.
reset role;
insert into public.care_recipients (id, full_name, created_by) values
  ('44000000-0000-0000-0000-000000000002', 'Jean', '14000000-0000-0000-0000-0000000000a1');
set local role authenticated;
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
insert into jetons
  select 'zoe-jean', token
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000002', 'zoe-inv@example.test');
reset role;
update public.circle_invitations set expires_at = now() - interval '1 minute'
 where care_recipient_id = '44000000-0000-0000-0000-000000000002';
set local role authenticated;
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'zoe-jean')),
  'P0001', 'invitation expired',
  'une invitation expirée est refusée'
);

-- 18. Sans compte, rien ne s'appelle.
set local role anon;
select throws_ok(
  $$select public.accept_circle_invitation('x')$$,
  '42501', null,
  'un visiteur sans compte n''accepte rien'
);

select * from finish();
rollback;
