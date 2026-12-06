-- Tests pgTAP du journal lu par le compte Aîné lié (AIN-02, #32).
-- Le compte lié lit seulement les nouvelles de sa propre fiche. Le cercle garde
-- ses lectures et aucune écriture n'est ouverte au compte Aîné.
--
-- La politique de #32 (20261206120500) est volontairement plus large que celle
-- de #35 (#217, 20261206121000) : cette dernière s'applique après sur une base
-- neuve et ajoute la restriction à l'EHPAD courant. Les données de ce test
-- restent dans un seul EHPAD, donc il passe avec l'une comme avec l'autre.
begin;
select plan(10);

-- Éliane et Gaston ont chacun un compte Aîné lié. Mathilde n'en a pas. Paula
-- est l'aidante principale d'Éliane, Oscar est extérieur, Fernand n'a aucun
-- lien et Erin travaille dans l'EHPAD qui publie les trois entrées.
insert into auth.users (id, email, raw_user_meta_data) values
  ('1a000000-0000-0000-0000-0000000000a1', 'eliane-recap@example.test', '{"display_name":"Éliane"}'),
  ('1a000000-0000-0000-0000-0000000000b2', 'gaston-recap@example.test', '{"display_name":"Gaston"}'),
  ('1a000000-0000-0000-0000-0000000000c3', 'paula-recap@example.test', '{"display_name":"Paula"}'),
  ('1a000000-0000-0000-0000-0000000000d4', 'oscar-recap@example.test', '{"display_name":"Oscar"}'),
  ('1a000000-0000-0000-0000-0000000000e5', 'fernand-recap@example.test', '{"display_name":"Fernand"}'),
  ('1a000000-0000-0000-0000-0000000000f6', 'erin-recap@example.test', '{"display_name":"Erin"}');

insert into public.organizations (id, name, type, address) values
  ('2a000000-0000-0000-0000-000000000001', 'EHPAD du Récap', 'ehpad', '12 rue des Tests, Arras');
insert into public.organization_staff (profile_id, organization_id) values
  ('1a000000-0000-0000-0000-0000000000f6', '2a000000-0000-0000-0000-000000000001');

insert into public.care_recipients (id, full_name, ehpad_id, created_by, account_id) values
  ('4a000000-0000-0000-0000-000000000001', 'Éliane', '2a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000c3', '1a000000-0000-0000-0000-0000000000a1'),
  ('4a000000-0000-0000-0000-000000000002', 'Gaston', '2a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000f6', '1a000000-0000-0000-0000-0000000000b2'),
  ('4a000000-0000-0000-0000-000000000003', 'Mathilde', '2a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000f6', null);

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('4a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000c3', 'principal', now());

insert into public.journal_entries
  (id, ehpad_id, care_recipient_id, author_id, content, entry_date, created_at)
values
  ('5a000000-0000-0000-0000-000000000001', '2a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000f6', 'Promenade au jardin', current_date, now()),
  ('5a000000-0000-0000-0000-000000000002', '2a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000f6', 'Atelier musique', current_date - 1, now() - interval '1 day'),
  ('5a000000-0000-0000-0000-000000000003', '2a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000002', '1a000000-0000-0000-0000-0000000000f6', 'Gymnastique douce', current_date, now());

-- 1. Éliane lit ses deux entrées, et aucune entrée de Gaston.
set local role authenticated;
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select results_eq(
  $$select count(*)::int,
    (select count(*)::int from public.journal_entries
     where id = '5a000000-0000-0000-0000-000000000003')
    from public.journal_entries
    where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002')$$,
  $$values (2, 0)$$,
  'Éliane lit ses deux entrées et jamais celle de Gaston'
);

-- 2. Gaston ne lit que son entrée.
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select results_eq(
  $$select id from public.journal_entries
    where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000003')$$,
  $$values ('5a000000-0000-0000-0000-000000000003'::uuid)$$,
  'Gaston lit seulement son entrée'
);

-- 3. La politique du cercle continue de rendre les entrées d'Éliane à Paula.
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select results_eq(
  $$select count(*)::int,
    (select count(*)::int from public.journal_entries
     where id = '5a000000-0000-0000-0000-000000000003')
    from public.journal_entries
    where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002')$$,
  $$values (2, 0)$$,
  'Paula lit toujours les deux entrées d''Éliane et aucune de Gaston'
);

-- 4. Un compte extérieur ne lit aucune des trois entrées.
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select count(*)::int from public.journal_entries
   where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000003')),
  0,
  'Oscar ne lit aucune entrée'
);

-- 5. Un compte sans lien ne lit rien non plus.
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from public.journal_entries
   where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000003')),
  0,
  'Fernand ne lit aucune entrée'
);

-- 6. La fonction de liaison rend la fiche d'Éliane.
set local request.jwt.claims = '{"sub":"1a000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  public.my_care_recipient_id(),
  '4a000000-0000-0000-0000-000000000001'::uuid,
  'my_care_recipient_id() rend la fiche d''Éliane'
);

-- 7. La lecture nouvelle ne donne aucun droit de publication.
select throws_ok(
  $$insert into public.journal_entries
    (ehpad_id, care_recipient_id, author_id, content)
    values ('2a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000001', '1a000000-0000-0000-0000-0000000000a1', 'Une entrée interdite')$$,
  '42501', null,
  'Éliane ne peut pas publier une entrée'
);

-- 8. L'update masqué par sa politique ne change pas le contenu.
update public.journal_entries
  set content = 'Contenu modifié par Éliane'
  where id = '5a000000-0000-0000-0000-000000000001';
reset role;

select is(
  (select content from public.journal_entries
   where id = '5a000000-0000-0000-0000-000000000001'),
  'Promenade au jardin',
  'L''update d''Éliane ne change aucune ligne et le contenu reste intact'
);

-- 9. Le delete ne supprime aucune des trois entrées.
set local role authenticated;
delete from public.journal_entries
  where id = '5a000000-0000-0000-0000-000000000001';
reset role;

select is(
  (select count(*)::int from public.journal_entries
   where id in ('5a000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000003')),
  3,
  'Le delete d''Éliane ne supprime aucune ligne et le total reste à trois'
);

-- 10. La politique additive est bien limitée aux comptes connectés.
select policy_roles_are(
  'public', 'journal_entries', 'journal_entries_select_own_account',
  array['authenticated'],
  'La politique du compte Aîné lié existe pour authenticated'
);

select * from finish();
rollback;
