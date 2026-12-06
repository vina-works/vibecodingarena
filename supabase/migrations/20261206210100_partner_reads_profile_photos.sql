-- Les partenaires lisent les portraits de leur equipe, de leurs residents
-- EHPAD et des personnes aidees inscrites a leurs activites (#283).
--
-- Pourquoi : l'Espace partenaire affiche les visages dans l'equipe de la
-- structure, le Journal EHPAD, les Carnets du mois et le pointage des inscrits.
-- Les fonctions can_read_profile_photo, list_organization_staff et
-- registered_care_recipient_names ne couvraient pas encore ces lectures.
-- Aucun droit d'ecriture n'est ajoute : can_write_profile_photo reste inchange.

-- 1. Lecture dans le bucket prive profile-photos.
create or replace function public.can_read_profile_photo(folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select folder = (select auth.uid())::text
    or exists (
      select 1 from public.profiles p
      where p.id::text = folder
        and (
          public.shares_circle_with(p.id)
          or exists (
            select 1
            from public.care_recipients cr
            join public.circle_members cm on cm.care_recipient_id = cr.id
            where cr.account_id = (select auth.uid())
              and cm.profile_id = p.id
              and cm.joined_at is not null
          )
          or exists (
            select 1
            from public.organization_staff os
            where os.organization_id = public.my_organization_id()
              and os.profile_id = p.id
          )
        )
    )
    or exists (
      select 1 from public.care_recipients cr
      where cr.id::text = folder
        and (
          public.is_in_circle(cr.id)
          or cr.account_id = (select auth.uid())
          or (
            cr.ehpad_id is not null
            and cr.ehpad_id = public.my_organization_id()
          )
          or exists (
            select 1
            from public.registrations r
            join public.activities a on a.id = r.activity_id
            where r.care_recipient_id = cr.id
              and r.status <> 'refusee'
              and a.organization_id = public.my_organization_id()
          )
        )
        -- Un id de personne aidee se choisit a l'insert : un dossier qui est
        -- l'id d'un profil reste celui du profil, jamais celui d'une fiche.
        and not exists (select 1 from public.profiles p where p.id = cr.id)
    );
$$;

revoke all on function public.can_read_profile_photo(text) from public, anon;
grant execute on function public.can_read_profile_photo(text) to authenticated;

-- 2. Equipe d'une structure : expose aussi photo_path (exception #264).
-- PostgreSQL refuse create or replace quand les colonnes de retour changent :
-- la fonction est recreee aussitot dans la meme transaction.
-- squawk-ignore ban-drop-function
drop function if exists public.list_organization_staff();
create function public.list_organization_staff()
returns table (
  profile_id uuid,
  display_name text,
  email text,
  created_at timestamptz,
  photo_path text
)
language sql
stable
security definer
set search_path = ''
as $$
  select os.profile_id, p.display_name, p.email, os.created_at, p.photo_path
  from public.organization_staff os
  join public.profiles p on p.id = os.profile_id
  where os.organization_id = public.my_organization_id()
  order by os.created_at asc;
$$;

revoke all on function public.list_organization_staff() from public, anon;
grant execute on function public.list_organization_staff() to authenticated;

-- 3. Inscrits aux activites d'une structure : expose aussi photo_path.
-- Meme contrainte PostgreSQL sur le type de retour : recreee aussitot.
-- squawk-ignore ban-drop-function
drop function if exists public.registered_care_recipient_names(uuid);
create function public.registered_care_recipient_names(p_activity_id uuid default null)
returns table (
  care_recipient_id uuid,
  full_name text,
  photo_path text
)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct cr.id, cr.full_name, cr.photo_path
  from public.registrations r
  join public.activities a on a.id = r.activity_id
  join public.care_recipients cr on cr.id = r.care_recipient_id
  where r.status <> 'refusee'
    and a.organization_id = public.my_organization_id()
    and (p_activity_id is null or r.activity_id = p_activity_id);
$$;

revoke all on function public.registered_care_recipient_names(uuid) from public, anon;
grant execute on function public.registered_care_recipient_names(uuid) to authenticated;
