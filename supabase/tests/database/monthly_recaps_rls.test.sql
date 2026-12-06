-- Tests pgTAP du Carnet du mois (public.monthly_recaps, bucket privé
-- monthly-recaps, RLS et planification pg_cron).
-- Lancer : npx supabase test db
begin;
select plan(54);

-- Données posées en superutilisateur :
-- Alice : aidante principale de Marcel (créatrice + rejointe).
-- Bob : membre du cercle de Marcel (rejoint).
-- Claire : invitée en attente sur Marcel (joined_at null, aucun accès).
-- Marcel : compte Aîné lié à la fiche de Marcel.
-- Denise : personnel de l'EHPAD Les Lilas où réside Marcel.
-- Eric : personnel du Club des Arts (association) où Marcel est inscrit, pas son EHPAD.
-- Paul : compte extérieur, aidant principal de Simonne.
insert into auth.users (id, email, raw_user_meta_data) values
  ('16000000-0000-0000-0000-0000000000a1', 'alice-recap@example.test', '{"display_name":"Alice"}'),
  ('16000000-0000-0000-0000-0000000000b2', 'bob-recap@example.test', '{"display_name":"Bob"}'),
  ('16000000-0000-0000-0000-0000000000c3', 'claire-recap@example.test', '{"display_name":"Claire"}'),
  ('16000000-0000-0000-0000-0000000000d4', 'marcel-recap@example.test', '{"display_name":"Marcel"}'),
  ('16000000-0000-0000-0000-0000000000e5', 'denise-recap@example.test', '{"display_name":"Denise"}'),
  ('16000000-0000-0000-0000-0000000000f6', 'eric-recap@example.test', '{"display_name":"Eric"}'),
  ('16000000-0000-0000-0000-000000000007', 'paul-recap@example.test', '{"display_name":"Paul"}');

insert into public.organizations (id, name, type, address) values
  ('26000000-0000-0000-0000-000000000001', 'EHPAD Les Lilas', 'ehpad', '4 rue des Lilas, Lyon'),
  ('26000000-0000-0000-0000-000000000002', 'Club des Arts', 'association', '8 rue des Arts, Lyon');

insert into public.organization_staff (profile_id, organization_id) values
  ('16000000-0000-0000-0000-0000000000e5', '26000000-0000-0000-0000-000000000001'),
  ('16000000-0000-0000-0000-0000000000f6', '26000000-0000-0000-0000-000000000002');

insert into public.care_recipients (id, full_name, ehpad_id, account_id, created_by) values
  ('46000000-0000-0000-0000-000000000001', 'Marcel', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000d4', '16000000-0000-0000-0000-0000000000a1'),
  ('46000000-0000-0000-0000-000000000002', 'Simonne', null, null, '16000000-0000-0000-0000-000000000007');

insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'principal', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000b2', 'membre', now()),
  ('46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000c3', 'membre', null),
  ('46000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-000000000007', 'principal', now());

-- Eric dirige une activité où Marcel est inscrit : il lit la fiche via
-- is_registered_in_my_org, mais ne doit pas lire le Carnet du mois de Marcel.
insert into public.activities (id, organization_id, title, starts_at, ends_at, location, capacity, theme) values
  ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000002', 'Peinture',
   now() + interval '1 day', now() + interval '1 day 2 hours', 'Atelier 1', 12, 'Peinture');

insert into public.registrations (activity_id, care_recipient_id, registered_by, status) values
  ('36000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-0000000000a1', 'acceptee');

-- 1. Schéma, colonnes, contraintes et privilèges.
select has_table('public', 'monthly_recaps', 'La table public.monthly_recaps existe');
select has_column('public', 'monthly_recaps', 'id', 'monthly_recaps a une colonne id');
select has_column('public', 'monthly_recaps', 'care_recipient_id', 'monthly_recaps a une colonne care_recipient_id');
select has_column('public', 'monthly_recaps', 'period_month', 'monthly_recaps a une colonne period_month');
select has_column('public', 'monthly_recaps', 'storage_path', 'monthly_recaps a une colonne storage_path');
select has_column('public', 'monthly_recaps', 'title', 'monthly_recaps a une colonne title');
select has_column('public', 'monthly_recaps', 'summary_stats', 'monthly_recaps a une colonne summary_stats');
select has_column('public', 'monthly_recaps', 'generated_at', 'monthly_recaps a une colonne generated_at');

select col_is_unique(
  'public', 'monthly_recaps', array['care_recipient_id', 'period_month'],
  'Un seul Carnet du mois par personne aidée et par mois'
);

select fk_ok(
  'public', 'monthly_recaps', 'care_recipient_id',
  'public', 'care_recipients', 'id',
  'care_recipient_id référence public.care_recipients(id)'
);

select ok(
  (select relrowsecurity
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'monthly_recaps'),
  'La RLS est activée sur public.monthly_recaps'
);

select ok(
  not has_table_privilege('anon', 'public.monthly_recaps', 'SELECT'),
  'anon n''a pas le droit SELECT sur public.monthly_recaps'
);
select ok(
  not has_table_privilege('authenticated', 'public.monthly_recaps', 'INSERT'),
  'authenticated n''a pas le droit INSERT sur public.monthly_recaps'
);
select ok(
  not has_table_privilege('authenticated', 'public.monthly_recaps', 'UPDATE'),
  'authenticated n''a pas le droit UPDATE sur public.monthly_recaps'
);
select ok(
  not has_table_privilege('authenticated', 'public.monthly_recaps', 'DELETE'),
  'authenticated n''a pas le droit DELETE sur public.monthly_recaps'
);
select ok(
  not has_function_privilege('anon', 'public.trigger_monthly_recap_batch()', 'EXECUTE'),
  'anon ne peut pas exécuter trigger_monthly_recap_batch()'
);
select ok(
  not has_function_privilege('authenticated', 'public.trigger_monthly_recap_batch()', 'EXECUTE'),
  'authenticated ne peut pas exécuter trigger_monthly_recap_batch()'
);

-- 2. Bucket privé monthly-recaps et planification pg_cron.
select is(
  (select public from storage.buckets where id = 'monthly-recaps'),
  false,
  'Le bucket monthly-recaps existe et est privé'
);
select is(
  (select allowed_mime_types from storage.buckets where id = 'monthly-recaps'),
  array['application/pdf'],
  'Le bucket monthly-recaps n''accepte que application/pdf'
);
select ok(
  (select file_size_limit from storage.buckets where id = 'monthly-recaps') > 0,
  'Le bucket monthly-recaps borne la taille des fichiers'
);
select is(
  (select schedule from cron.job where jobname = 'generate-monthly-recaps'),
  '0 6 1 * *',
  'Le job pg_cron generate-monthly-recaps est planifié le 1er de chaque mois'
);

-- 3. Contraintes de données et insertion serveur (en superutilisateur).
insert into public.monthly_recaps (
  id, care_recipient_id, period_month, storage_path, title, summary_stats
) values
  ('66000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000001',
   '2026-11', '46000000-0000-0000-0000-000000000001/2026-11.pdf',
   'Carnet de novembre 2026', '{"activities_count":3}'::jsonb),
  ('66000000-0000-0000-0000-000000000002', '46000000-0000-0000-0000-000000000002',
   '2026-11', '46000000-0000-0000-0000-000000000002/2026-11.pdf',
   'Carnet de novembre 2026', '{}'::jsonb);

insert into storage.objects (bucket_id, name) values
  ('monthly-recaps', '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  ('monthly-recaps', '46000000-0000-0000-0000-000000000002/2026-11.pdf');

select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-13', 'p/2026-13.pdf', 'Invalide')$$,
  '23514', null,
  'Un period_month hors 01..12 est refusé'
);
select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-1', 'p/2026-1.pdf', 'Invalide')$$,
  '23514', null,
  'Un period_month sans zéro initial est refusé'
);
select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-11', '46000000-0000-0000-0000-000000000001/2026-11.pdf', 'Doublon')$$,
  '23505', null,
  'Un doublon (care_recipient_id, period_month) est refusé'
);

-- 4. Visiteur anonyme : aucun accès.
set local role anon;

select throws_ok(
  $$select count(*) from public.monthly_recaps$$,
  '42501', null,
  'anon ne lit pas public.monthly_recaps'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name in (
       '46000000-0000-0000-0000-000000000001/2026-11.pdf',
       '46000000-0000-0000-0000-000000000002/2026-11.pdf'
     )),
  0,
  'anon ne lit aucun PDF dans monthly-recaps'
);

-- 5. Alice, aidante principale de Marcel : lecture autorisée, écriture refusée.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  1,
  'Alice lit le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000002'),
  0,
  'Alice ne lit pas le Carnet du mois de Simonne'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  1,
  'Alice lit le PDF de Marcel dans monthly-recaps'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000002/2026-11.pdf'),
  0,
  'Alice ne lit pas le PDF de Simonne dans monthly-recaps'
);

select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-12', '46000000-0000-0000-0000-000000000001/2026-12.pdf', 'Piratage')$$,
  '42501', null,
  'Alice ne peut pas insérer directement dans monthly_recaps'
);
select throws_ok(
  $$update public.monthly_recaps set title = 'Modifié'
    where id = '66000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Alice ne peut pas modifier directement monthly_recaps'
);
select throws_ok(
  $$delete from public.monthly_recaps
    where id = '66000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'Alice ne peut pas supprimer directement dans monthly_recaps'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('monthly-recaps', '46000000-0000-0000-0000-000000000001/2026-12.pdf')$$,
  '42501', null,
  'Alice ne peut pas déposer directement dans monthly-recaps'
);

update storage.objects
   set metadata = '{"hack":true}'::jsonb
 where bucket_id = 'monthly-recaps'
   and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf';

reset role;
select is(
  (select metadata->>'hack' from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  null,
  'Alice ne peut pas modifier un objet dans monthly-recaps'
);

-- 6. Bob, membre accepté du cercle : lit Marcel, pas Simonne.
set local role authenticated;
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000b2","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  1,
  'Bob (membre accepté) lit le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  1,
  'Bob lit le PDF de Marcel dans monthly-recaps'
);
select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000002'),
  0,
  'Bob ne lit pas le Carnet du mois de Simonne'
);

-- 7. Marcel, compte Aîné lié : lit son propre Carnet et son PDF, écriture refusée.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000d4","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  1,
  'Marcel (compte Aîné lié) lit son Carnet du mois'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  1,
  'Marcel lit son PDF dans monthly-recaps'
);
select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000002'),
  0,
  'Marcel ne lit pas le Carnet du mois de Simonne'
);
select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-12', '46000000-0000-0000-0000-000000000001/2026-12.pdf', 'Piratage')$$,
  '42501', null,
  'Marcel ne peut pas insérer directement dans monthly_recaps'
);

-- 8. Denise, personnel de l'EHPAD de Marcel : lit Marcel, pas Simonne, écriture refusée.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000e5","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  1,
  'Denise (EHPAD de Marcel) lit le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  1,
  'Denise lit le PDF de Marcel dans monthly-recaps'
);
select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000002'),
  0,
  'Denise ne lit pas le Carnet du mois de Simonne'
);
select throws_ok(
  $$insert into public.monthly_recaps (care_recipient_id, period_month, storage_path, title)
    values ('46000000-0000-0000-0000-000000000001', '2026-12', '46000000-0000-0000-0000-000000000001/2026-12.pdf', 'Piratage')$$,
  '42501', null,
  'Denise ne peut pas insérer directement dans monthly_recaps'
);

-- 9. Claire, invitée en attente (joined_at null) : aucun accès.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000c3","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  0,
  'Claire (invitée non acceptée) ne lit pas le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  0,
  'Claire ne lit pas le PDF de Marcel dans monthly-recaps'
);

-- 10. Eric, structure avec inscription acceptée mais pas EHPAD résident : aucun accès.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-0000000000f6","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  0,
  'Eric (structure d''activité non EHPAD) ne lit pas le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  0,
  'Eric ne lit pas le PDF de Marcel dans monthly-recaps'
);

-- 11. Paul, compte extérieur (cercle de Simonne) : isolé de Marcel, lit Simonne.
set local request.jwt.claims = '{"sub":"16000000-0000-0000-0000-000000000007","role":"authenticated"}';

select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000001'),
  0,
  'Paul ne lit pas le Carnet du mois de Marcel'
);
select is(
  (select count(*)::int from storage.objects
   where bucket_id = 'monthly-recaps'
     and name = '46000000-0000-0000-0000-000000000001/2026-11.pdf'),
  0,
  'Paul ne lit pas le PDF de Marcel dans monthly-recaps'
);
select is(
  (select count(*)::int from public.monthly_recaps
   where id = '66000000-0000-0000-0000-000000000002'),
  1,
  'Paul lit le Carnet du mois de Simonne'
);

-- 12. Aucune politique d'écriture sur storage.objects pour monthly-recaps.
reset role;
select ok(
  not exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and cmd in ('INSERT', 'UPDATE', 'DELETE')
      and (
        coalesce(qual, '') like '%monthly-recaps%'
        or coalesce(with_check, '') like '%monthly-recaps%'
      )
  ),
  'Aucune politique d''écriture n''est ouverte sur le bucket monthly-recaps'
);

select * from finish();
rollback;
