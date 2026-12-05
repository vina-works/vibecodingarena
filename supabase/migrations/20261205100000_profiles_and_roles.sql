-- Profils + rôles (user, client, moderator, admin) avec RLS.
-- Principe : la base est la source de vérité. Même si le front se trompe, Postgres refuse.

create type public.app_role as enum ('user', 'client', 'moderator', 'admin');

create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  email        text not null,
  display_name text check (display_name is null or char_length(display_name) between 1 and 60),
  role         public.app_role not null default 'user',
  created_at   timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Lecture du rôle de l'utilisateur courant. SECURITY DEFINER pour éviter la récursion RLS
-- quand une policy de profiles veut lire profiles.
create function public.current_app_role()
returns public.app_role
language sql
stable
security definer
set search_path = ''
as $$
  select role from public.profiles where id = (select auth.uid());
$$;

revoke all on function public.current_app_role() from public, anon;
grant execute on function public.current_app_role() to authenticated;

-- Droits de table : on part de zéro et on n'ouvre que le nécessaire.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated; -- jamais la colonne role !

-- Chacun lit son profil ; admin et modérateur lisent tous les profils.
create policy "profiles_select_own"
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);

create policy "profiles_select_staff"
  on public.profiles for select to authenticated
  using (public.current_app_role() in ('admin', 'moderator'));

-- Chacun modifie son propre profil (et seulement display_name, cf. grant de colonne ci-dessus).
create policy "profiles_update_own"
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Création automatique du profil à l'inscription (rôle 'user' par défaut).
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, display_name)
  values (
    new.id,
    new.email,
    nullif(left(new.raw_user_meta_data ->> 'display_name', 60), '')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Seul moyen de changer un rôle : cette fonction, réservée aux admins.
create function public.set_user_role(target uuid, new_role public.app_role)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.current_app_role() is distinct from 'admin' then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if target = (select auth.uid()) then
    raise exception 'cannot change your own role' using errcode = '42501';
  end if;

  update public.profiles set role = new_role where id = target;
end;
$$;

revoke all on function public.set_user_role(uuid, public.app_role) from public, anon;
grant execute on function public.set_user_role(uuid, public.app_role) to authenticated;
