-- Tests pgTAP de la contrainte sur public.activities.photos
-- (migration 20261207100700_activities_photos_constraint.sql).
-- Lancer : npx supabase test db
begin;
select plan(13);

insert into public.organizations (id, name, type, address) values
  ('12000000-0000-0000-0000-0000000000b1', 'Club des Lilas', 'association', '12 rue Nationale, Lille');

-- 1. Cas valides : tableau vide, chemin <uuid>/photo.jpg, prefixe activity-photos/, URL https://.
select lives_ok(
  $$insert into public.activities (
      id, organization_id, title, starts_at, ends_at, location, capacity, theme, photos
    ) values (
      '12000000-0000-0000-0000-0000000000c1',
      '12000000-0000-0000-0000-0000000000b1',
      'Atelier peinture',
      now() + interval '1 day',
      now() + interval '1 day 2 hours',
      'Salle A',
      10,
      'creatif',
      array[
        '12000000-0000-0000-0000-0000000000c1/photo.jpg',
        'activity-photos/12000000-0000-0000-0000-0000000000c1/atelier_2.png',
        'https://example.test/storage/v1/object/public/activity-photos/12000000-0000-0000-0000-0000000000c1/photo.jpg'
      ]
    )$$,
  'Chemin <uuid>/photo.jpg, prefixe activity-photos/ et URL https:// valides sont acceptes'
);

-- 2. Refus d'un encodage %2e%2e (traversee encodee).
select throws_ok(
  $$update public.activities
    set photos = array['%2e%2e/profile-photos/12000000-0000-0000-0000-0000000000a1/photo.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant %2e%2e est refusee'
);

-- 3. Refus d'une traversee directe ../.
select throws_ok(
  $$update public.activities
    set photos = array['../x']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant ../ est refusee'
);

-- 4. Refus d'une URI javascript:.
select throws_ok(
  $$update public.activities
    set photos = array['javascript:alert(1)']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une URI javascript: est refusee'
);

-- 5. Refus d'une URL http:// non chiffree.
select throws_ok(
  $$update public.activities
    set photos = array['http://example.test/photo.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une URL http:// est refusee'
);

-- 6. Refus d'une URL https:// avec identifiants user:pass@.
select throws_ok(
  $$update public.activities
    set photos = array['https://user:pass@example.test/photo.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une URL https:// avec identifiants user:pass@ est refusee'
);

-- 7. Refus d'une entree avec antislash, query string ou fragment.
select throws_ok(
  $$update public.activities
    set photos = array['12000000-0000-0000-0000-0000000000c1\photo.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant un antislash est refusee'
);

select throws_ok(
  $$update public.activities
    set photos = array['https://example.test/photo.jpg?token=secret']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant ? est refusee'
);

select throws_ok(
  $$update public.activities
    set photos = array['https://example.test/photo.jpg#frag']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant # est refusee'
);

-- 8. Refus d'un caractere de controle.
select throws_ok(
  $$update public.activities
    set photos = array['https://example.test/photo' || chr(10) || '.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree contenant un caractere de controle est refusee'
);

-- 9. Refus d'une entree depassant 500 caracteres.
select throws_ok(
  $$update public.activities
    set photos = array['https://example.test/' || repeat('a', 490) || '.jpg']
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Une entree depassant 500 caracteres est refusee'
);

-- 10. Borne de 20 photos : exactement 20 acceptees, 21 refusees.
select lives_ok(
  $$update public.activities
    set photos = (
      select array_agg('12000000-0000-0000-0000-0000000000c1/p' || i || '.jpg')
      from generate_series(1, 20) as i
    )
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  'Exactement 20 photos sont acceptees'
);

-- 11. Refus de plus de 20 photos.
select throws_ok(
  $$update public.activities
    set photos = (
      select array_agg('12000000-0000-0000-0000-0000000000c1/p' || i || '.jpg')
      from generate_series(1, 21) as i
    )
    where id = '12000000-0000-0000-0000-0000000000c1'$$,
  '23514', null,
  'Plus de 20 photos sont refusees'
);

select * from finish();
rollback;
