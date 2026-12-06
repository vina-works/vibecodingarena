-- Jeu de démo : Robert, 84 ans, et le cercle du pitch deck, chacun avec son
-- portrait. Chargé par `npx supabase db reset` (config.jsonc, db.seed). Les
-- portraits sont des photos Unsplash libres de droits ; les personnes, les
-- noms et les comptes sont inventés. Les fichiers viennent de
-- supabase/seed/profile-photos/, déposés dans le bucket par la CLI
-- (config.jsonc, storage.buckets). Mot de passe de tous les comptes :
-- demo-simone, à ne jamais charger sur une pile ouverte au public.

-- 1. Les comptes. Le profil naît du déclencheur on_auth_user_created.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
)
select '00000000-0000-0000-0000-000000000000'::uuid, u.id::uuid, 'authenticated', 'authenticated',
       u.email, extensions.crypt('demo-simone', extensions.gen_salt('bf')), now(),
       '{"provider":"email","providers":["email"]}', u.meta::jsonb, now(), now(),
       '', '', '', ''
from (values
  ('d0000000-0000-4000-8000-0000000000a1', 'demo-antoine@example.test', '{"display_name":"Antoine"}'),
  ('d0000000-0000-4000-8000-0000000000a2', 'demo-kate@example.test', '{"display_name":"Kate"}'),
  ('d0000000-0000-4000-8000-0000000000a3', 'demo-maxime@example.test', '{"display_name":"Maxime"}'),
  ('d0000000-0000-4000-8000-0000000000a4', 'demo-pierre@example.test', '{"display_name":"Pierre"}'),
  ('d0000000-0000-4000-8000-0000000000a5', 'demo-manu@example.test', '{"display_name":"Manu"}'),
  ('d0000000-0000-4000-8000-0000000000a6', 'demo-pierre-yves@example.test', '{"display_name":"Pierre-Yves"}'),
  ('d0000000-0000-4000-8000-0000000000a7', 'demo-nadia@example.test', '{"display_name":"Nadia"}'),
  ('d0000000-0000-4000-8000-0000000000a8', 'demo-robert@example.test', '{"display_name":"Robert"}')
) as u (id, email, meta)
on conflict (id) do nothing;

-- La connexion par e-mail demande une identité par compte.
insert into auth.identities (id, user_id, provider_id, identity_data, provider, created_at, updated_at)
select u.id, u.id, u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now()
from auth.users u
where u.email like 'demo-%@example.test'
on conflict do nothing;

-- 2. Les profils : nom complet et photo.
update public.profiles set full_name = 'Antoine Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a1/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a1';
update public.profiles set full_name = 'Kate Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a2/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a2';
update public.profiles set full_name = 'Maxime Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a3/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a3';
update public.profiles set full_name = 'Pierre Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a4/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a4';
update public.profiles set full_name = 'Emmanuel Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a5/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a5';
update public.profiles set full_name = 'Pierre-Yves Lefort', photo_path = 'd0000000-0000-4000-8000-0000000000a6/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a6';
update public.profiles set full_name = 'Nadia Benali', photo_path = 'd0000000-0000-4000-8000-0000000000a7/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a7';
update public.profiles set full_name = 'Robert Martin', photo_path = 'd0000000-0000-4000-8000-0000000000a8/photo.jpg' where id = 'd0000000-0000-4000-8000-0000000000a8';

-- 3. Robert, la personne aidée, lié à son compte Aîné.
insert into public.care_recipients (id, full_name, birth_date, city, interests, created_by, account_id, photo_path)
values ('d0000000-0000-4000-8000-0000000000c1', 'Robert Martin', '1942-03-14', 'Saint-Amand-les-Eaux',
        array['Pêche', 'Belote', 'Jardin'], 'd0000000-0000-4000-8000-0000000000a1', 'd0000000-0000-4000-8000-0000000000a8', 'd0000000-0000-4000-8000-0000000000c1/photo.jpg')
on conflict (id) do nothing;

-- 4. Le cercle : Antoine, aidant principal, et cinq proches.
insert into public.circle_members (care_recipient_id, profile_id, role, joined_at) values
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a1', 'principal', now()),
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a2', 'membre', now()),
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a3', 'membre', now()),
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a4', 'membre', now()),
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a5', 'membre', now()),
  ('d0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a6', 'membre', now())
on conflict (care_recipient_id, profile_id) do nothing;

-- 5. Nadia, agente du CCAS de la commune de Robert.
insert into public.organizations (id, name, type, address)
values ('d0000000-0000-4000-8000-0000000000e1', 'CCAS de Saint-Amand-les-Eaux', 'ccas', 'Place du Marché, Saint-Amand-les-Eaux')
on conflict (id) do nothing;

insert into public.organization_staff (profile_id, organization_id)
values ('d0000000-0000-4000-8000-0000000000a7', 'd0000000-0000-4000-8000-0000000000e1')
on conflict (profile_id) do nothing;

-- 6. Quelques messages du cercle de Robert (fil de l'onglet Cercle).
insert into public.circle_messages (id, care_recipient_id, author_id, body, created_at) values
  ('d0000000-0000-4000-8000-0000000000f1', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a3',
   'Il a planté les tulipes, il était ravi.', date_trunc('day', now()) - interval '3 days' + interval '16 hours 20 minutes'),
  ('d0000000-0000-4000-8000-0000000000f2', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a2',
   'Papa, tu as aimé le jardin ?', date_trunc('day', now()) + interval '10 hours 2 minutes'),
  ('d0000000-0000-4000-8000-0000000000f3', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a3',
   'Je l''emmène jeudi prochain aussi !', date_trunc('day', now()) + interval '10 hours 40 minutes'),
  ('d0000000-0000-4000-8000-0000000000f4', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a1',
   'Super. Je prends les courses mardi.', date_trunc('day', now()) + interval '10 hours 41 minutes'),
  ('d0000000-0000-4000-8000-0000000000f5', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a8',
   'Oui, beaucoup. Merci Maxime.', date_trunc('day', now()) + interval '10 hours 45 minutes')
on conflict (id) do nothing;

-- Un message entre aidants : Robert (compte Aîné) ne le voit pas.
insert into public.circle_messages (id, care_recipient_id, author_id, body, caregivers_only, created_at) values
  ('d0000000-0000-4000-8000-0000000000f6', 'd0000000-0000-4000-8000-0000000000c1', 'd0000000-0000-4000-8000-0000000000a1',
   'Je l''ai trouvé un peu fatigué hier, on en parle ce soir ?', true, date_trunc('day', now()) + interval '11 hours')
on conflict (id) do nothing;
