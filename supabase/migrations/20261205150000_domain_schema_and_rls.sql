-- Schéma métier complet et politiques RLS pour l'app famille/aînés.
-- Tables : organizations, care_recipients, circle_members, tasks,
--          activities, registrations, journal_entries + colonnes sur profiles.

-- 1. Structures (associations, CCAS, EHPAD, mairies).
create table if not exists public.organizations (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(name) between 2 and 120),
  type       text not null check (type in ('association', 'ccas', 'ehpad', 'mairie')),
  address    text not null check (char_length(address) between 2 and 200),
  created_at timestamptz not null default now()
);

alter table public.organizations enable row level security;

-- 2. Colonnes additives sur public.profiles (sans casser vca_auth).
alter table public.profiles
  add column if not exists full_name text,
  add column if not exists phone text,
  add column if not exists organization_id uuid references public.organizations (id) on delete set null;

-- 3. Personnes aidées.
create table if not exists public.care_recipients (
  id         uuid primary key default gen_random_uuid(),
  full_name  text not null check (char_length(full_name) between 1 and 120),
  birth_date date,
  ehpad_id   uuid references public.organizations (id) on delete set null,
  interests  text[] not null default '{}',
  created_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.care_recipients enable row level security;

-- 4. Membres du cercle familial autour d'une personne aidée.
create table if not exists public.circle_members (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  profile_id        uuid not null references public.profiles (id) on delete cascade,
  role              text not null check (role in ('principal', 'membre')),
  invited_at        timestamptz not null default now(),
  joined_at         timestamptz,
  unique (care_recipient_id, profile_id)
);

alter table public.circle_members enable row level security;

-- 5. Tâches du planning partagé (dont les accompagnements aux activités).
create table if not exists public.tasks (
  id                uuid primary key default gen_random_uuid(),
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  title             text not null check (char_length(title) between 1 and 200),
  type              text not null check (type in ('rdv', 'course', 'depense', 'accompagnement')),
  due_at            timestamptz,
  assigned_to       uuid references public.profiles (id) on delete set null,
  status            text not null default 'a_faire' check (status in ('a_faire', 'en_attente', 'pris_en_charge', 'fait')),
  amount            numeric,
  note              text not null default '',
  source            text not null default 'manuel' check (source in ('manuel', 'dictee_ia')),
  created_by        uuid not null references public.profiles (id) on delete cascade,
  created_at        timestamptz not null default now()
);

alter table public.tasks enable row level security;

-- 6. Activités publiées par les structures.
create table if not exists public.activities (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations (id) on delete cascade,
  title           text not null check (char_length(title) between 2 and 120),
  description     text not null default '',
  starts_at       timestamptz not null,
  ends_at         timestamptz not null check (ends_at >= starts_at),
  location        text not null check (char_length(location) between 2 and 200),
  capacity        integer not null check (capacity between 1 and 500),
  theme           text not null check (char_length(theme) between 2 and 60),
  photos          text[] not null default '{}',
  created_at      timestamptz not null default now()
);

alter table public.activities enable row level security;

-- 7. Inscriptions (proposition -> acceptee / refusee sur la même ligne).
create table if not exists public.registrations (
  id                uuid primary key default gen_random_uuid(),
  activity_id       uuid not null references public.activities (id) on delete cascade,
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  registered_by     uuid not null references public.profiles (id) on delete cascade,
  task_id           uuid references public.tasks (id) on delete set null,
  status            text not null default 'proposee' check (status in ('proposee', 'acceptee', 'refusee')),
  created_at        timestamptz not null default now(),
  unique (activity_id, care_recipient_id)
);

alter table public.registrations enable row level security;

-- 8. Journal EHPAD (nouvelles publiées par la structure pour les familles).
create table if not exists public.journal_entries (
  id                uuid primary key default gen_random_uuid(),
  ehpad_id          uuid not null references public.organizations (id) on delete cascade,
  care_recipient_id uuid not null references public.care_recipients (id) on delete cascade,
  author_id         uuid not null references public.profiles (id) on delete cascade,
  content           text not null check (char_length(content) between 1 and 2000),
  mood              text,
  meal              text,
  entry_date        date not null default current_date,
  created_at        timestamptz not null default now()
);

alter table public.journal_entries enable row level security;

-- Fonctions d'aide RLS (SECURITY DEFINER pour éviter toute récursion entre tables).
create or replace function public.my_organization_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select organization_id from public.profiles where id = (select auth.uid());
$$;

revoke all on function public.my_organization_id() from public, anon;
grant execute on function public.my_organization_id() to authenticated;

-- Seul moyen de se rattacher à une structure : la créer. La structure et le
-- rattachement de son créateur naissent dans la même transaction, si bien
-- qu'aucun compte ne peut prendre une structure existante, même sans staff.
create or replace function public.create_organization(p_name text, p_type text, p_address text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller               uuid := (select auth.uid());
  current_organization uuid;
  new_organization     uuid;
begin
  if caller is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  -- Le verrou sur la ligne du profil empêche deux appels simultanés de créer
  -- deux structures dont une resterait sans staff.
  select organization_id into current_organization
    from public.profiles
    where id = caller
    for update;

  if not found then
    raise exception 'profile not found' using errcode = '42501';
  end if;

  if current_organization is not null then
    raise exception 'already attached to an organization' using errcode = '42501';
  end if;

  insert into public.organizations (name, type, address)
    values (p_name, p_type, p_address)
    returning id into new_organization;

  update public.profiles
    set organization_id = new_organization
    where id = caller;

  return new_organization;
end;
$$;

revoke all on function public.create_organization(text, text, text) from public, anon;
grant execute on function public.create_organization(text, text, text) to authenticated;

create or replace function public.is_in_circle(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.circle_members
    where care_recipient_id = target_care_recipient
      and profile_id = (select auth.uid())
  )
  or exists (
    select 1 from public.care_recipients
    where id = target_care_recipient
      and created_by = (select auth.uid())
  );
$$;

revoke all on function public.is_in_circle(uuid) from public, anon;
grant execute on function public.is_in_circle(uuid) to authenticated;

create or replace function public.is_staff_of_activity(target_activity uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.activities
    where id = target_activity
      and organization_id = public.my_organization_id()
  );
$$;

revoke all on function public.is_staff_of_activity(uuid) from public, anon;
grant execute on function public.is_staff_of_activity(uuid) to authenticated;

-- Une inscription refusée ne laisse pas la structure lire la fiche de la personne aidée.
create or replace function public.is_registered_in_my_org(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.registrations r
    join public.activities a on a.id = r.activity_id
    where r.care_recipient_id = target_care_recipient
      and r.status <> 'refusee'
      and a.organization_id = public.my_organization_id()
  );
$$;

revoke all on function public.is_registered_in_my_org(uuid) from public, anon;
grant execute on function public.is_registered_in_my_org(uuid) to authenticated;

create or replace function public.task_belongs_to_care_recipient(target_task uuid, target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tasks
    where id = target_task
      and care_recipient_id = target_care_recipient
  );
$$;

revoke all on function public.task_belongs_to_care_recipient(uuid, uuid) from public, anon;
grant execute on function public.task_belongs_to_care_recipient(uuid, uuid) to authenticated;

-- Vrai si la personne aidée est hébergée par la structure du compte connecté.
create or replace function public.is_my_resident(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.care_recipients
    where id = target_care_recipient
      and ehpad_id = public.my_organization_id()
  );
$$;

revoke all on function public.is_my_resident(uuid) from public, anon;
grant execute on function public.is_my_resident(uuid) to authenticated;

-- Vrai si le compte connecté et target_profile font partie d'un même cercle :
-- créateur de la personne aidée, ou membre qui a accepté (joined_at rempli).
-- Une invitation en attente ne suffit pas : on ne lit pas le profil d'un
-- inconnu en l'invitant.
create or replace function public.shares_circle_with(target_profile uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  with mine as (
    select care_recipient_id as id from public.circle_members
      where profile_id = (select auth.uid()) and joined_at is not null
    union
    select id from public.care_recipients where created_by = (select auth.uid())
  ),
  theirs as (
    select care_recipient_id as id from public.circle_members
      where profile_id = target_profile and joined_at is not null
    union
    select id from public.care_recipients where created_by = target_profile
  )
  select exists (select 1 from mine join theirs using (id));
$$;

revoke all on function public.shares_circle_with(uuid) from public, anon;
grant execute on function public.shares_circle_with(uuid) to authenticated;

-- La colonne phone n'est lisible par personne en direct (voir les droits de
-- profiles plus bas) : chacun lit son propre téléphone par cette fonction.
create or replace function public.my_phone()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select phone from public.profiles where id = (select auth.uid());
$$;

revoke all on function public.my_phone() from public, anon;
grant execute on function public.my_phone() to authenticated;

-- Droits de table et politiques RLS.

-- profiles : organization_id ne s'écrit que par create_organization.
grant update (full_name, phone) on public.profiles to authenticated;

-- La RLS filtre des lignes, pas des colonnes : les membres d'un cercle lisent
-- le profil des autres membres, donc phone sort des colonnes lisibles.
-- Lister les colonnes ici : une colonne ajoutée plus tard reste illisible tant
-- qu'on ne l'ajoute pas.
revoke select on public.profiles from authenticated;
grant select (id, email, display_name, role, created_at, full_name, organization_id)
  on public.profiles to authenticated;

drop policy if exists "profiles_select_circle" on public.profiles;
create policy "profiles_select_circle"
  on public.profiles for select to authenticated
  using (public.shares_circle_with(id));

-- organizations : pas d'insert direct, la création passe par create_organization.
revoke all on public.organizations from anon, authenticated;
grant select on public.organizations to authenticated;
grant update (name, type, address) on public.organizations to authenticated;

drop policy if exists "organizations_select_authenticated" on public.organizations;
create policy "organizations_select_authenticated"
  on public.organizations for select to authenticated
  using (true);

drop policy if exists "organizations_update_own" on public.organizations;
create policy "organizations_update_own"
  on public.organizations for update to authenticated
  using (id = public.my_organization_id())
  with check (id = public.my_organization_id());

-- care_recipients
revoke all on public.care_recipients from anon, authenticated;
grant select, insert on public.care_recipients to authenticated;
grant update (full_name, birth_date, ehpad_id, interests) on public.care_recipients to authenticated;

drop policy if exists "care_recipients_select" on public.care_recipients;
create policy "care_recipients_select"
  on public.care_recipients for select to authenticated
  using (
    created_by = (select auth.uid())
    or public.is_in_circle(id)
    or ehpad_id = public.my_organization_id()
    or public.is_registered_in_my_org(id)
  );

drop policy if exists "care_recipients_insert" on public.care_recipients;
create policy "care_recipients_insert"
  on public.care_recipients for insert to authenticated
  with check (created_by = (select auth.uid()));

drop policy if exists "care_recipients_update" on public.care_recipients;
create policy "care_recipients_update"
  on public.care_recipients for update to authenticated
  using (public.is_in_circle(id))
  with check (public.is_in_circle(id));

-- circle_members
revoke all on public.circle_members from anon, authenticated;
grant select, insert, delete on public.circle_members to authenticated;
grant update (role, joined_at) on public.circle_members to authenticated;

drop policy if exists "circle_members_select" on public.circle_members;
create policy "circle_members_select"
  on public.circle_members for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or profile_id = (select auth.uid())
  );

-- Ajouter quelqu'un d'autre au cercle, c'est l'inviter : joined_at reste vide
-- jusqu'à ce qu'il accepte. Sans ça, n'importe quel compte se ferait un cercle,
-- y mettrait un inconnu « déjà membre » et lirait son profil (profiles_select_circle).
drop policy if exists "circle_members_insert" on public.circle_members;
create policy "circle_members_insert"
  on public.circle_members for insert to authenticated
  with check (
    public.is_in_circle(care_recipient_id)
    and (profile_id = (select auth.uid()) or joined_at is null)
  );

-- Une politique ne voit pas l'ancienne ligne : ce trigger réserve au membre
-- lui-même le changement de son joined_at (accepter l'invitation).
create or replace function public.circle_members_guard_joined_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.joined_at is distinct from old.joined_at
     and (select auth.uid()) is not null
     and new.profile_id is distinct from (select auth.uid()) then
    raise exception 'only the member can accept an invitation' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.circle_members_guard_joined_at() from public, anon, authenticated;

drop trigger if exists circle_members_guard_joined_at on public.circle_members;
create trigger circle_members_guard_joined_at
  before update of joined_at on public.circle_members
  for each row
  execute function public.circle_members_guard_joined_at();

drop policy if exists "circle_members_update" on public.circle_members;
create policy "circle_members_update"
  on public.circle_members for update to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or profile_id = (select auth.uid())
  )
  with check (
    public.is_in_circle(care_recipient_id)
    or profile_id = (select auth.uid())
  );

drop policy if exists "circle_members_delete" on public.circle_members;
create policy "circle_members_delete"
  on public.circle_members for delete to authenticated
  using (public.is_in_circle(care_recipient_id));

-- tasks
revoke all on public.tasks from anon, authenticated;
grant select, insert, delete on public.tasks to authenticated;
grant update (title, type, due_at, assigned_to, status, amount, note) on public.tasks to authenticated;

drop policy if exists "tasks_select" on public.tasks;
create policy "tasks_select"
  on public.tasks for select to authenticated
  using (public.is_in_circle(care_recipient_id));

drop policy if exists "tasks_insert" on public.tasks;
create policy "tasks_insert"
  on public.tasks for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and public.is_in_circle(care_recipient_id)
  );

drop policy if exists "tasks_update" on public.tasks;
create policy "tasks_update"
  on public.tasks for update to authenticated
  using (public.is_in_circle(care_recipient_id))
  with check (public.is_in_circle(care_recipient_id));

drop policy if exists "tasks_delete" on public.tasks;
create policy "tasks_delete"
  on public.tasks for delete to authenticated
  using (public.is_in_circle(care_recipient_id));

-- activities
revoke all on public.activities from anon, authenticated;
grant select, insert, delete on public.activities to authenticated;
grant update (title, description, starts_at, ends_at, location, capacity, theme, photos) on public.activities to authenticated;

drop policy if exists "activities_select_authenticated" on public.activities;
create policy "activities_select_authenticated"
  on public.activities for select to authenticated
  using (true);

drop policy if exists "activities_insert_staff" on public.activities;
create policy "activities_insert_staff"
  on public.activities for insert to authenticated
  with check (organization_id = public.my_organization_id());

drop policy if exists "activities_update_staff" on public.activities;
create policy "activities_update_staff"
  on public.activities for update to authenticated
  using (organization_id = public.my_organization_id())
  with check (organization_id = public.my_organization_id());

drop policy if exists "activities_delete_staff" on public.activities;
create policy "activities_delete_staff"
  on public.activities for delete to authenticated
  using (organization_id = public.my_organization_id());

-- registrations
revoke all on public.registrations from anon, authenticated;
grant select, insert, delete on public.registrations to authenticated;
grant update (status, task_id) on public.registrations to authenticated;

drop policy if exists "registrations_select" on public.registrations;
create policy "registrations_select"
  on public.registrations for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or public.is_staff_of_activity(activity_id)
  );

-- Une structure n'inscrit à son activité qu'une personne aidée qu'elle héberge.
drop policy if exists "registrations_insert" on public.registrations;
create policy "registrations_insert"
  on public.registrations for insert to authenticated
  with check (
    registered_by = (select auth.uid())
    and (
      public.is_in_circle(care_recipient_id)
      or (
        public.is_staff_of_activity(activity_id)
        and public.is_my_resident(care_recipient_id)
      )
    )
  );

-- Même règle en politique restrictive, sous un autre nom : elle tient encore si
-- une migration ultérieure remplace registrations_insert et oublie le lien.
-- Sans elle, une structure inscrirait n'importe quelle personne aidée, puis
-- lirait sa fiche par is_registered_in_my_org. Elle porte aussi le contrôle de
-- task_id que registrations_update fait à l'update.
drop policy if exists "registrations_insert_linked_care_recipient" on public.registrations;
create policy "registrations_insert_linked_care_recipient"
  on public.registrations
  as restrictive
  for insert to authenticated
  with check (
    (
      public.is_in_circle(care_recipient_id)
      or public.is_my_resident(care_recipient_id)
    )
    and (
      task_id is null
      or public.task_belongs_to_care_recipient(task_id, care_recipient_id)
    )
  );

drop policy if exists "registrations_update" on public.registrations;
create policy "registrations_update"
  on public.registrations for update to authenticated
  using (public.is_in_circle(care_recipient_id))
  with check (
    public.is_in_circle(care_recipient_id)
    and (
      task_id is null
      or public.task_belongs_to_care_recipient(task_id, care_recipient_id)
    )
  );

drop policy if exists "registrations_delete" on public.registrations;
create policy "registrations_delete"
  on public.registrations for delete to authenticated
  using (public.is_in_circle(care_recipient_id));

-- journal_entries
revoke all on public.journal_entries from anon, authenticated;
grant select, insert, delete on public.journal_entries to authenticated;
grant update (content, mood, meal, entry_date) on public.journal_entries to authenticated;

drop policy if exists "journal_entries_select" on public.journal_entries;
create policy "journal_entries_select"
  on public.journal_entries for select to authenticated
  using (
    public.is_in_circle(care_recipient_id)
    or ehpad_id = public.my_organization_id()
  );

-- L'EHPAD n'écrit que sur ses propres résidents. Une personne aidée qui quitte
-- l'EHPAD sort aussi de l'update : l'ancienne structure ne réécrit plus ses nouvelles.
drop policy if exists "journal_entries_insert" on public.journal_entries;
create policy "journal_entries_insert"
  on public.journal_entries for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and ehpad_id = public.my_organization_id()
    and public.is_my_resident(care_recipient_id)
  );

drop policy if exists "journal_entries_update" on public.journal_entries;
create policy "journal_entries_update"
  on public.journal_entries for update to authenticated
  using (
    author_id = (select auth.uid())
    and ehpad_id = public.my_organization_id()
    and public.is_my_resident(care_recipient_id)
  )
  with check (
    author_id = (select auth.uid())
    and ehpad_id = public.my_organization_id()
    and public.is_my_resident(care_recipient_id)
  );

drop policy if exists "journal_entries_delete" on public.journal_entries;
create policy "journal_entries_delete"
  on public.journal_entries for delete to authenticated
  using (
    author_id = (select auth.uid())
    and ehpad_id = public.my_organization_id()
  );
