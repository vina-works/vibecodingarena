-- Tests pgTAP du titre d'une nouvelle et de la lecture par le compte Aîné lié
-- (migration 20261206120000_journal_entry_title_elder_read.sql, #35) :
-- la colonne title est nullable et bornée à 120 caractères, le compte Aîné
-- lié lit les nouvelles de sa fiche dans son EHPAD actuel seulement, sans
-- aucun droit d'écriture, et le cercle et le personnel gardent leurs accès.
-- Lancer : npx supabase test db
-- Chaque test ne compte que les lignes de ses propres comptes.
begin;
select plan(20);

-- Éliane et Gaston, comptes Aînés ; Paula, aidante principale d'Éliane ;
-- Nora, personnel de l'EHPAD A ; Oscar, compte extérieur sans lien.
insert into auth.users (id, email, raw_user_meta_data) values
  ('17000000-0000-0000-0000-0000000000a1', 'eliane-journal@example.test', '{"display_name":"Eliane"}'),
  ('17000000-0000-0000-0000-0000000000b2', 'gaston-journal@example.test', '{"display_name":"Gaston"}'),
  ('17000000-0000-0000-0000-0000000000c3', 'paula-journal@example.test', '{"display_name":"Paula"}'),
  ('17000000-0000-0000-0000-0000000000d4', 'nora-journal@example.test', '{"display_name":"Nora"}'),
  ('17000000-0000-0000-0000-0000000000e5', 'oscar-journal@example.test', '{"display_name":"Oscar"}');

-- En superutilisateur : les EHPAD A et B, l'association C, les fiches,
-- les rattachements de staff et de cercle.
insert into public.organizations (id, name, type, address) values
  ('27000000-0000-0000-0000-000000000001', 'EHPAD des Tilleuls', 'ehpad', '10 rue des Tilleuls'),
  ('27000000-0000-0000-0000-000000000002', 'EHPAD des Chênes', 'ehpad', '20 allée des Chênes'),
  ('27000000-0000-0000-0000-000000000003', 'Club des Aînés', 'association', '1 place de la Mairie');

-- Nora est membre du personnel de l'EHPAD A.
insert into public.organization_staff (profile_id, organization_id) values
  ('17000000-0000-0000-0000-0000000000d4', '27000000-0000-0000-0000-000000000001');

-- Éliane est dans l'EHPAD A, Gaston dans le B.
insert into public.care_recipients (id, full_name, ehpad_id, created_by, account_id) values
  ('47000000-0000-0000-0000-000000000001', 'Éliane', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000c3', '17000000-0000-0000-0000-0000000000a1'),
  ('47000000-0000-0000-0000-000000000002', 'Gaston', '27000000-0000-0000-0000-000000000002', '17000000-0000-0000-0000-0000000000b2', '17000000-0000-0000-0000-0000000000b2');

-- Paula est aidante principale du cercle d'Éliane.
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000c3', 'principal', now());

-- Trois nouvelles :
-- e1 : pour Éliane dans A (titrée)
-- e2 : pour Éliane dans B (sans titre, simule un ancien établissement)
-- e3 : pour Gaston dans B (titrée)
insert into public.journal_entries (id, ehpad_id, care_recipient_id, author_id, title, content, entry_date) values
  ('77000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000d4', 'Atelier poterie', 'Éliane a façonné un joli vase ce matin.', '2026-12-06'),
  ('77000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', '47000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-0000000000d4', null, 'Ancienne nouvelle dans un autre établissement.', '2026-11-15'),
  ('77000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000002', '47000000-0000-0000-0000-000000000002', '17000000-0000-0000-0000-0000000000d4', 'Balade au parc', 'Gaston a profité du soleil d''automne.', '2026-12-06');

-- 1. Le schéma et les droits sur title.
select has_column(
  'public', 'journal_entries', 'title',
  'journal_entries a une colonne title'
);

select col_is_null(
  'public', 'journal_entries', 'title',
  'title accepte les valeurs nulles'
);

select ok(
  has_column_privilege('authenticated', 'public.journal_entries', 'title', 'UPDATE'),
  'Un compte connecté peut mettre à jour title'
);

-- Refus d'un titre de plus de 120 caractères.
select throws_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, title, content)
    values (
      '27000000-0000-0000-0000-000000000001',
      '47000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-0000000000d4',
      repeat('a', 121),
      'Contenu valide'
    )$$,
  '23514', null,
  'Un titre de 121 caractères est refusé par la contrainte check'
);

-- 2. Visiteur anonyme.
set local role anon;

select throws_ok(
  $$select public.my_care_recipient_ehpad_id()$$,
  '42501', null,
  'anon ne peut pas exécuter my_care_recipient_ehpad_id()'
);

select throws_ok(
  $$select count(*) from public.journal_entries$$,
  '42501', null,
  'anon ne lit pas journal_entries'
);

-- 3. Éliane, compte Aîné lié à sa fiche dans l'EHPAD A.
set local role authenticated;
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  public.my_care_recipient_ehpad_id(),
  '27000000-0000-0000-0000-000000000001'::uuid,
  'my_care_recipient_ehpad_id() rend l''EHPAD A pour Éliane'
);

select set_eq(
  $$select id from public.journal_entries
    where id in (
      '77000000-0000-0000-0000-000000000001',
      '77000000-0000-0000-0000-000000000002',
      '77000000-0000-0000-0000-000000000003'
    )$$,
  array['77000000-0000-0000-0000-000000000001'::uuid],
  'Éliane ne voit que la nouvelle e1 de sa fiche dans son EHPAD actuel'
);

select results_eq(
  $$select title, content from public.journal_entries
    where id = '77000000-0000-0000-0000-000000000001'$$,
  $$values ('Atelier poterie'::text, 'Éliane a façonné un joli vase ce matin.'::text)$$,
  'Éliane lit le titre et le contenu de sa nouvelle'
);

select throws_ok(
  $$insert into public.journal_entries (ehpad_id, care_recipient_id, author_id, content)
    values (
      '27000000-0000-0000-0000-000000000001',
      '47000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-0000000000a1',
      'Tentative de publication par le compte Aîné'
    )$$,
  '42501', null,
  'Éliane ne peut pas insérer de nouvelle'
);

select is_empty(
  $$update public.journal_entries
    set content = 'Modification interdite'
    where id = '77000000-0000-0000-0000-000000000001'
    returning id$$,
  'Éliane ne peut pas modifier sa nouvelle'
);

select is_empty(
  $$delete from public.journal_entries
    where id = '77000000-0000-0000-0000-000000000001'
    returning id$$,
  'Éliane ne peut pas supprimer sa nouvelle'
);

-- 4. Paula, aidante principale dans le cercle d'Éliane.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  public.my_care_recipient_ehpad_id(),
  null,
  'my_care_recipient_ehpad_id() rend null pour Paula'
);

select set_eq(
  $$select id from public.journal_entries
    where id in (
      '77000000-0000-0000-0000-000000000001',
      '77000000-0000-0000-0000-000000000002',
      '77000000-0000-0000-0000-000000000003'
    )$$,
  array['77000000-0000-0000-0000-000000000001'::uuid, '77000000-0000-0000-0000-000000000002'::uuid],
  'Paula (cercle) voit e1 et e2 mais pas e3'
);

-- 5. Nora, personnel de l'EHPAD A.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select set_eq(
  $$select id from public.journal_entries
    where id in (
      '77000000-0000-0000-0000-000000000001',
      '77000000-0000-0000-0000-000000000002',
      '77000000-0000-0000-0000-000000000003'
    )$$,
  array['77000000-0000-0000-0000-000000000001'::uuid],
  'Nora (personnel A) ne voit que e1 (EHPAD A)'
);

-- Nora peut modifier le titre d'une nouvelle de son EHPAD.
select lives_ok(
  $$update public.journal_entries
    set title = 'Atelier céramique'
    where id = '77000000-0000-0000-0000-000000000001'$$,
  'Nora peut modifier le titre d''une nouvelle de son EHPAD'
);

-- 6. Gaston, compte Aîné lié à sa fiche dans l'EHPAD B.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  public.my_care_recipient_ehpad_id(),
  '27000000-0000-0000-0000-000000000002'::uuid,
  'my_care_recipient_ehpad_id() rend l''EHPAD B pour Gaston'
);

select set_eq(
  $$select id from public.journal_entries
    where id in (
      '77000000-0000-0000-0000-000000000001',
      '77000000-0000-0000-0000-000000000002',
      '77000000-0000-0000-0000-000000000003'
    )$$,
  array['77000000-0000-0000-0000-000000000003'::uuid],
  'Gaston ne voit que e3 (sa fiche dans l''EHPAD B)'
);

-- 7. Oscar, compte extérieur sans lien.
set local request.jwt.claims = '{"sub":"17000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  public.my_care_recipient_ehpad_id(),
  null,
  'my_care_recipient_ehpad_id() rend null pour Oscar'
);

select is_empty(
  $$select id from public.journal_entries
    where id in (
      '77000000-0000-0000-0000-000000000001',
      '77000000-0000-0000-0000-000000000002',
      '77000000-0000-0000-0000-000000000003'
    )$$,
  'Oscar ne voit aucune nouvelle'
);

select * from finish();
rollback;
