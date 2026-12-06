-- Une visite est un type d'activité (#36, AIN-06).
--
-- Pourquoi : la personne aidée voit ses visites dans son agenda, comme ses
-- activités. Tout le monde peut lui en proposer une : un membre de son cercle,
-- ou la structure qui l'héberge. Une visite de la famille n'a donc ni structure
-- ni lieu obligatoires. Elle passe par le circuit existant : une inscription
-- `proposee` à laquelle la personne aidée répond (AIN-04).
--
-- Quatre garde-fous, parce qu'une visite n'est pas une activité publique :
--   1. une visite ne se lit que par le cercle et le compte Aîné lié (tant que
--      l'accès est actif, #260) et la structure qui l'a proposée
--      (activities_select_authenticated lisait tout) ;
--   2. l'API n'écrit jamais une visite en direct (ni insertion, ni modification,
--      ni suppression, ni photo) : seule propose_visit le fait ;
--   3. seule la personne aidée répond à une visite (son cercle, quand elle n'a
--      pas de compte Aîné) ;
--   4. une visite acceptée ne crée aucune tâche d'accompagnement (décision de
--      Terence, 6 décembre) : on ne l'accompagne pas, on la reçoit.
-- L'annulation d'une visite acceptée, avec ses colonnes et sa notification, est une
-- PR à part (#36).

-- 1. Le type, la personne aidée visitée et l'auteur de la proposition. Les
--    colonnes ne sont pas dans les droits d'insertion et de mise à jour de
--    authenticated : l'API ne les pose pas. Si le compte du visiteur est supprimé,
--    la visite reste dans l'agenda et le journal de la personne aidée, sans
--    auteur (décision de Terence, 6 décembre) : created_by passe à null. La
--    contrainte de forme ne l'exige donc pas ; propose_visit, seul chemin
--    d'écriture, le pose toujours.
alter table public.activities
  add column if not exists type text not null default 'activite'
    check (type in ('activite', 'visite')),
  add column if not exists care_recipient_id uuid
    references public.care_recipients (id) on delete cascade,
  add column if not exists created_by uuid
    references public.profiles (id) on delete set null;

-- 2. Une visite de la famille n'a ni structure ni lieu. La contrainte de forme
--    ci-dessous garde ces deux champs obligatoires pour une activité ordinaire.
-- squawk-ignore ban-drop-not-null
alter table public.activities alter column organization_id drop not null;
-- squawk-ignore ban-drop-not-null
alter table public.activities alter column location drop not null;

-- 3. La forme de chaque type. Une activité ordinaire garde ce qu'elle exigeait.
--    Une visite vise une personne aidée, a un auteur et un thème fixe. Une
--    contrainte posée not valid puis validée : les lignes existantes sont toutes
--    des activités ordinaires, la validation passe.
-- La contrainte naît dans cette migration : le drop ne retire aucune garantie
-- qu'un client connaîtrait, il rend seulement le fichier rejouable.
-- squawk-ignore ban-drop-constraint
alter table public.activities drop constraint if exists activities_type_shape;
alter table public.activities
  add constraint activities_type_shape check (
    (
      type = 'activite'
      and organization_id is not null
      and location is not null
      and care_recipient_id is null
    )
    or (
      type = 'visite'
      and care_recipient_id is not null
      and theme = 'Visite'
    )
  ) not valid;
-- La table compte quelques centaines de lignes et la migration passe hors trafic
-- sur la pile tenkko (voir .squawk.toml) : la validation dans la même transaction
-- ne bloque rien de réel.
-- squawk-ignore constraint-missing-not-valid
alter table public.activities validate constraint activities_type_shape;

-- 4. La lecture. Une activité ordinaire reste lisible par tous les comptes
--    connectés ; une visite, par ceux qui la concernent seulement. Une seule
--    politique, remplacée : une politique permissive de plus ouvrirait tout.
drop policy if exists "activities_select_authenticated" on public.activities;
create policy "activities_select_authenticated"
  on public.activities for select to authenticated
  using (
    type = 'activite'
    or (
      (
        public.is_in_circle(care_recipient_id)
        or care_recipient_id = (select public.my_care_recipient_id())
      )
      -- Sans accès actif (#260), le cercle et le compte Aîné ne lisent plus la visite.
      and public.has_active_access(care_recipient_id)
    )
    or (
      organization_id is not null
      and organization_id = (select public.my_organization_id())
      -- Même réserve que 20261206180000 : un compte du cercle ne compte jamais
      -- comme structure, sinon un membre bloqué rouvrirait sa lecture.
      and not public.is_in_circle(care_recipient_id)
      and care_recipient_id is distinct from (select public.my_care_recipient_id())
    )
  );

-- 4 bis. L'écriture. Le personnel d'une structure modifie et supprime les
--    activités de sa structure, pas ses visites : une visite ne se déplace pas,
--    ne perd pas son lieu ni le pseudo de son visiteur, et ne disparaît pas en
--    emportant son inscription. Les anciennes politiques sont remplacées, pas
--    doublées. L'insertion garde sa forme : le type ne se pose pas par l'API.
drop policy if exists "activities_update_staff" on public.activities;
create policy "activities_update_staff"
  on public.activities for update to authenticated
  using (type = 'activite' and organization_id = public.my_organization_id())
  with check (type = 'activite' and organization_id = public.my_organization_id());

drop policy if exists "activities_delete_staff" on public.activities;
create policy "activities_delete_staff"
  on public.activities for delete to authenticated
  using (type = 'activite' and organization_id = public.my_organization_id());

-- Les photos d'une activité vivent dans un dossier public à son identifiant : le
-- personnel n'en dépose pas dans celui d'une visite.
drop policy if exists "activity_photos_staff_insert" on storage.objects;
create policy "activity_photos_staff_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'activity-photos'
    and exists (
      select 1
      from public.activities a
      where a.id::text = (storage.foldername(name))[1]
        and a.type = 'activite'
        and a.organization_id = public.my_organization_id()
    )
  );

drop policy if exists "activity_photos_staff_update" on storage.objects;
create policy "activity_photos_staff_update"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'activity-photos'
    and exists (
      select 1
      from public.activities a
      where a.id::text = (storage.foldername(name))[1]
        and a.type = 'activite'
        and a.organization_id = public.my_organization_id()
    )
  )
  with check (
    bucket_id = 'activity-photos'
    and exists (
      select 1
      from public.activities a
      where a.id::text = (storage.foldername(name))[1]
        and a.type = 'activite'
        and a.organization_id = public.my_organization_id()
    )
  );

drop policy if exists "activity_photos_staff_delete" on storage.objects;
create policy "activity_photos_staff_delete"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'activity-photos'
    and exists (
      select 1
      from public.activities a
      where a.id::text = (storage.foldername(name))[1]
        and a.type = 'activite'
        and a.organization_id = public.my_organization_id()
    )
  );

-- 5. Une inscription à une visite n'est jamais écrite en direct : seule
--    propose_visit (security definer, qui contourne la RLS) la crée. La politique
--    ne laisse passer que les activités ordinaires. Elle lit activities avec les
--    droits de l'appelant, sans fonction security definer : la visite d'un autre
--    cercle lui est masquée, donc refusée aussi, et rien ne révèle qu'un
--    identifiant est celui d'une visite. Sans elle, un membre du cercle qui
--    supprime l'inscription d'une visite (permis sans compte Aîné, voir 5 bis)
--    la réinsérait à sa guise.
drop policy if exists "registrations_insert_ordinary_activity" on public.registrations;
create policy "registrations_insert_ordinary_activity"
  on public.registrations
  as restrictive
  for insert to authenticated
  with check (
    exists (
      select 1 from public.activities a
      where a.id = activity_id and a.type = 'activite'
    )
  );

-- 5 bis. Qui répond à une visite. Seule la personne aidée accepte ou refuse une
--    visite (décision de Terence, 6 décembre) : ni le visiteur ni le
--    cercle ne répondent à sa place, et personne ne défait sa réponse. Sans
--    compte Aîné lié, elle ne peut pas répondre : son cercle le fait pour elle,
--    comme pour une activité, sauf le visiteur, qui ne répond pas à sa propre
--    visite. Une activité ordinaire garde ses règles. Les deux
--    politiques sont restrictives : elles s'ajoutent à registrations_update,
--    registrations_update_own_account et registrations_delete, sans les remplacer.
--    Le visiteur ne retire donc pas sa proposition. L'annulation d'une visite
--    acceptée par la personne aidée est une PR à part (#36).
create or replace function public.registration_answerable_by_me(
  target_activity uuid,
  target_care_recipient uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    not exists (
      select 1 from public.activities
      where id = target_activity and type = 'visite'
    )
    or target_care_recipient = (select public.my_care_recipient_id())
    or (
      public.is_in_circle(target_care_recipient)
      and not exists (
        select 1 from public.care_recipients
        where id = target_care_recipient and account_id is not null
      )
      -- Le visiteur ne répond pas à sa propre visite.
      and not exists (
        select 1 from public.activities
        where id = target_activity and created_by = (select auth.uid())
      )
    );
$$;

revoke all on function public.registration_answerable_by_me(uuid, uuid) from public, anon;
grant execute on function public.registration_answerable_by_me(uuid, uuid) to authenticated;

drop policy if exists "registrations_update_visit_answer" on public.registrations;
create policy "registrations_update_visit_answer"
  on public.registrations
  as restrictive
  for update to authenticated
  using (public.registration_answerable_by_me(activity_id, care_recipient_id))
  with check (public.registration_answerable_by_me(activity_id, care_recipient_id));

drop policy if exists "registrations_delete_visit_answer" on public.registrations;
create policy "registrations_delete_visit_answer"
  on public.registrations
  as restrictive
  for delete to authenticated
  using (public.registration_answerable_by_me(activity_id, care_recipient_id));

-- 6. Pas de tâche d'accompagnement pour une visite. Même corps que la version de
--    20261206132000, avec une seule sortie de plus : le type de l'activité.
create or replace function public.create_accompaniment_task()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  activity_title    text;
  activity_starts   timestamptz;
  activity_location text;
  activity_type     text;
  new_task_id       uuid;
begin
  if new.status <> 'acceptee' then
    return null;
  end if;

  if tg_op = 'UPDATE' and old.status = 'acceptee' then
    return null;
  end if;
  if new.task_id is not null then
    return null;
  end if;

  if (select auth.uid()) is not null
     and not public.is_in_circle(new.care_recipient_id)
     and public.my_care_recipient_id() is distinct from new.care_recipient_id then
    return null;
  end if;

  select a.title, a.starts_at, a.location, a.type
    into activity_title, activity_starts, activity_location, activity_type
    from public.activities a
    where a.id = new.activity_id;

  -- Une visite se reçoit, elle ne s'accompagne pas : aucune tâche.
  if activity_type = 'visite' then
    return null;
  end if;

  -- Le créateur est le compte qui accepte : un membre du cercle, ou le compte
  -- Aîné lié (décision de Terence, 6 décembre). Sans compte (appel serveur),
  -- la tâche reste au nom du membre qui a proposé l'activité.
  insert into public.tasks (care_recipient_id, title, type, due_at, note, created_by)
  values (
    new.care_recipient_id,
    'Accompagnement : ' || activity_title,
    'accompagnement',
    activity_starts,
    'Lieu : ' || activity_location,
    coalesce((select auth.uid()), new.registered_by)
  )
  returning id into new_task_id;

  update public.registrations
    set task_id = new_task_id
    where id = new.id;

  return null;
end;
$$;

revoke all on function public.create_accompaniment_task() from public, anon, authenticated;

-- 7. Proposer une visite. Un membre du cercle la propose en son nom, sans
--    structure. Le personnel d'une structure la propose à l'une de ses résidentes,
--    avec un lieu. La visite et son inscription `proposee` naissent ensemble.
--    Le titre porte le pseudo du visiteur, qui s'affiche toujours à la personne
--    aidée (décision de Terence, 6 décembre).
create or replace function public.propose_visit(
  p_care_recipient_id uuid,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_description text default '',
  p_location text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id    uuid := (select auth.uid());
  org_id       uuid;
  visitor_name text;
  new_activity uuid;
begin
  if caller_id is null then
    raise exception 'Connecte-toi pour proposer une visite.' using errcode = '42501';
  end if;

  -- Un champ « lieu » laissé vide ou rempli d'espaces n'est pas un lieu.
  -- btrim avec la liste explicite des espaces, comme #168 : la classe `\s` dépend
  -- de la collation et laisse passer l'insécable.
  p_location := nullif(
    btrim(p_location, U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000'),
    ''
  );

  if public.is_in_circle(p_care_recipient_id) then
    -- Sans accès actif (essai fini, abonnement annulé, #260), le cercle ne
    -- propose plus rien. La fonction contourne la RLS : elle vérifie donc
    -- l'accès elle-même. Le personnel de la structure garde sa porte (voir
    -- 20261206180000), comme pour les autres données de la personne aidée.
    if not public.has_active_access(p_care_recipient_id) then
      raise exception 'L''accès de ce cercle est suspendu. L''aidant principal peut le rouvrir depuis l''abonnement.';
    end if;
    org_id := null;
  elsif public.is_my_resident(p_care_recipient_id) then
    org_id := public.my_organization_id();
  else
    raise exception 'Tu ne peux proposer une visite qu''à une personne de ton cercle.'
      using errcode = '42501';
  end if;

  if p_starts_at is null or p_ends_at is null or p_ends_at < p_starts_at then
    raise exception 'La visite ne peut pas finir avant de commencer.' using errcode = '22023';
  end if;
  if p_starts_at <= now() then
    raise exception 'La visite doit commencer plus tard.' using errcode = '22023';
  end if;
  if char_length(coalesce(p_description, '')) > 500 then
    raise exception 'Le message de la visite fait 500 caractères au plus.' using errcode = '22023';
  end if;
  if p_location is not null and char_length(p_location) not between 2 and 200 then
    raise exception 'Le lieu fait de 2 à 200 caractères.' using errcode = '22023';
  end if;
  -- Une structure garde son lieu ; une visite de la famille peut s'en passer.
  if org_id is not null and p_location is null then
    raise exception 'Indique le lieu de la visite.' using errcode = '22023';
  end if;

  -- Le visiteur est nommé par son pseudo, sinon par le prénom de son nom complet.
  -- On ne se rabat jamais sur l'adresse e-mail : la personne aidée la verrait
  -- (décision de Terence). Sans nom, le titre reste « Visite ».
  select coalesce(
      nullif(btrim(display_name), ''),
      nullif(split_part(btrim(full_name), ' ', 1), '')
    )
    into visitor_name
    from public.profiles
    where id = caller_id;

  insert into public.activities (
    organization_id, title, description, starts_at, ends_at, location, theme,
    type, care_recipient_id, created_by
  )
  values (
    org_id,
    left(coalesce('Visite de ' || visitor_name, 'Visite'), 120),
    coalesce(p_description, ''),
    p_starts_at,
    p_ends_at,
    p_location,
    'Visite',
    'visite',
    p_care_recipient_id,
    caller_id
  )
  returning id into new_activity;

  insert into public.registrations (activity_id, care_recipient_id, registered_by)
  values (new_activity, p_care_recipient_id, caller_id);

  return new_activity;
end;
$$;

revoke all on function public.propose_visit(uuid, timestamptz, timestamptz, text, text)
  from public, anon;
grant execute on function public.propose_visit(uuid, timestamptz, timestamptz, text, text)
  to authenticated;
