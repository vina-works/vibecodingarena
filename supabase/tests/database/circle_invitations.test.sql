-- Tests pgTAP des invitations (migration 20261205250000_circle_invitations.sql,
-- #13), selon les arbitrages de Terence : seul l'aidant principal invite et
-- annule, tout le cercle accepté voit les invitations, l'empreinte du jeton ne
-- se lit jamais, et le lien vaut une fois pour quiconque l'ouvre.
-- Lancer : npx supabase test db
begin;
select plan(23);

-- Paul a créé Rose (principal). Hugo est principal accepté sans l'avoir créée.
-- Mia est membre (a accepté), Ivan est invité sans avoir accepté, Zoé n'est
-- dans aucun cercle. Léa et Tom sont invités ; Tom a déjà une ligne en attente.
insert into auth.users (id, email, raw_user_meta_data) values
  ('14000000-0000-0000-0000-0000000000a1', 'paul-inv@example.test', '{"display_name":"Paul"}'),
  ('14000000-0000-0000-0000-0000000000b2', 'mia-inv@example.test', '{"display_name":"Mia"}'),
  ('14000000-0000-0000-0000-0000000000c3', 'ivan-inv@example.test', '{"display_name":"Ivan"}'),
  ('14000000-0000-0000-0000-0000000000d4', 'zoe-inv@example.test', '{"display_name":"Zoé"}'),
  ('14000000-0000-0000-0000-0000000000e5', 'lea-inv@example.test', '{"display_name":"Léa"}'),
  ('14000000-0000-0000-0000-0000000000f6', 'tom-inv@example.test', '{"display_name":"Tom"}'),
  ('14000000-0000-0000-0000-0000000000a7', 'hugo-inv@example.test', '{"display_name":"Hugo"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('44000000-0000-0000-0000-000000000001', 'Rose', '14000000-0000-0000-0000-0000000000a1');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000a7', 'principal', now()),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('44000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-0000000000f6', 'membre', null);

create temporary table jetons (who text primary key, token text, id uuid);
grant all on jetons to authenticated;

set local role authenticated;

-- 1. Zoé, hors du cercle, n'invite pas.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test')$$,
  '42501', 'only the principal caregiver can invite',
  'un compte hors du cercle n''invite pas'
);

-- 2. Ivan, invité qui n'a pas accepté, n'invite pas.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test')$$,
  '42501', 'only the principal caregiver can invite',
  'un invité qui n''a pas accepté n''invite pas'
);

-- 3. Mia, simple membre, n'invite pas (Q2).
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'lea-inv@example.test')$$,
  '42501', 'only the principal caregiver can invite',
  'un simple membre n''invite pas'
);

-- Paul, créateur et principal.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

-- 4. Une adresse mal formée est refusée.
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'pas-une-adresse')$$,
  '22023', 'invalid email',
  'une adresse mal formée est refusée'
);

-- 5. Un membre qui a déjà accepté n'est pas réinvité.
select throws_ok(
  $$select public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'MIA-inv@example.test')$$,
  '23505', 'already a circle member',
  'on n''invite pas quelqu''un qui est déjà membre'
);

-- 6. Paul invite Léa : adresse en minuscules, sans espaces, rôle membre.
insert into jetons
  select 'lea', token, invitation_id
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', '  Lea-INV@example.test ');
select results_eq(
  $$select email, role, invited_by::text from public.circle_invitations$$,
  $$values ('lea-inv@example.test', 'membre', '14000000-0000-0000-0000-0000000000a1')$$,
  'le principal invite, adresse normalisée, rôle membre'
);

-- 7. Hugo, principal accepté sans avoir créé Rose, invite aussi.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a7","role":"authenticated"}';
insert into jetons
  select 'tom', token, invitation_id
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'tom-inv@example.test');
insert into jetons
  select 'annulee', token, invitation_id
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000001', 'autre@example.test');
select is(
  (select count(*)::int from public.circle_invitations),
  3,
  'un principal accepté invite'
);

-- 8. L'empreinte du jeton ne se lit pas par l'API.
select throws_ok(
  $$select token_hash from public.circle_invitations$$,
  '42501', null,
  'l''empreinte du jeton ne se lit pas'
);

-- 9. Personne n'écrit directement dans la table.
select throws_ok(
  $$insert into public.circle_invitations (care_recipient_id, email, token_hash)
    values ('44000000-0000-0000-0000-000000000001', 'x@example.test', '\x00')$$,
  '42501', null,
  'on ne crée une invitation que par la fonction'
);

-- 10. Mia, membre acceptée, voit les invitations (Q5) mais n'en annule aucune.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is(
  (select count(*)::int from public.circle_invitations),
  3,
  'un membre accepté voit les invitations'
);
select is(
  public.revoke_circle_invitation((select id from jetons where who = 'annulee')),
  false,
  'un simple membre n''annule pas une invitation'
);

-- 11. Ivan, invité en attente, et Zoé, hors du cercle, ne voient rien.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000c3","role":"authenticated"}';
select is_empty(
  $$select id from public.circle_invitations$$,
  'un invité qui n''a pas accepté ne lit pas les invitations'
);
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select is_empty(
  $$select id from public.circle_invitations$$,
  'un compte hors du cercle ne lit pas les invitations'
);

-- 12. Paul annule une invitation (Q4).
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is(
  public.revoke_circle_invitation((select id from jetons where who = 'annulee')),
  true,
  'le principal annule une invitation'
);

-- Zoé ouvre les liens.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

-- 13. Un jeton inconnu est refusé.
select throws_ok(
  $$select public.accept_circle_invitation('inconnu')$$,
  'P0002', 'invitation not found',
  'un jeton inconnu est refusé'
);

-- 14. Un lien annulé est refusé.
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'annulee')),
  'P0001', 'invitation revoked',
  'un lien annulé est refusé'
);

-- 15. Le lien de Léa vaut pour quiconque l'ouvre (Q7) : Zoé rejoint Rose.
select is(
  public.accept_circle_invitation((select token from jetons where who = 'lea')),
  '44000000-0000-0000-0000-000000000001'::uuid,
  'l''acceptation rend la personne aidée'
);
select results_eq(
  $$select role, joined_at is not null from public.circle_members
     where profile_id = '14000000-0000-0000-0000-0000000000d4'$$,
  $$values ('membre', true)$$,
  'celui qui ouvre le lien devient membre, accepté, jamais principal'
);

-- 16. Le jeton ne sert qu'une fois.
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'lea')),
  'P0001', 'invitation already used',
  'un jeton déjà utilisé est refusé'
);

-- 17. Tom, qui avait une ligne en attente, accepte : sa ligne passe acceptée.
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

-- 18. Une invitation expirée est refusée.
reset role;
insert into public.care_recipients (id, full_name, created_by) values
  ('44000000-0000-0000-0000-000000000002', 'Jean', '14000000-0000-0000-0000-0000000000a1');
set local role authenticated;
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
insert into jetons
  select 'jean', token, invitation_id
    from public.create_circle_invitation('44000000-0000-0000-0000-000000000002', 'lea-inv@example.test');
reset role;
update public.circle_invitations set expires_at = now() - interval '1 minute'
 where care_recipient_id = '44000000-0000-0000-0000-000000000002';
set local role authenticated;
set local request.jwt.claims = '{"sub":"14000000-0000-0000-0000-0000000000e5","role":"authenticated"}';
select throws_ok(
  format($$select public.accept_circle_invitation(%L)$$, (select token from jetons where who = 'jean')),
  'P0001', 'invitation expired',
  'une invitation expirée est refusée'
);

-- 19. Sans compte, rien ne s'appelle.
set local role anon;
select throws_ok(
  $$select public.accept_circle_invitation('x')$$,
  '42501', null,
  'un visiteur sans compte n''accepte rien'
);

select * from finish();
rollback;
