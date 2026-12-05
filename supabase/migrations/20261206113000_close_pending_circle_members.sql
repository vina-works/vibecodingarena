-- #158 : on ferme l'invitation à l'ancienne (arbitrage de Terence, 5 décembre).
--
-- Avant, une ligne de circle_members sans joined_at (un invité qui n'a pas
-- accepté) comptait comme membre pour is_in_circle : l'invité lisait la fiche,
-- les tâches et les inscriptions, et modifiait la fiche. Et tout membre, même
-- simple `membre`, créait une telle ligne pour n'importe quel compte.
--
-- Désormais on invite seulement par lien (circle_invitations, #13), et
-- accept_circle_invitation, security definer, insère la ligne hors RLS.
-- Les lignes en attente qui existent déjà restent lisibles par le cercle et par
-- l'invité lui-même (« Invité ») jusqu'à leur retrait.

-- 1. Seul compte le membre qui a accepté, en plus du créateur de la personne
--    aidée. Toutes les politiques et fonctions qui appellent is_in_circle
--    (care_recipients, circle_members, tasks, registrations, journal_entries,
--    create_accompaniment_task, tasks_guard_paid_by, Edge Function
--    extract-items) se resserrent avec elle. Même prédicat que
--    is_joined_in_circle (20261206090000).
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
      and joined_at is not null
  )
  or exists (
    select 1 from public.care_recipients
    where id = target_care_recipient
      and created_by = (select auth.uid())
  );
$$;

revoke all on function public.is_in_circle(uuid) from public, anon;
grant execute on function public.is_in_circle(uuid) to authenticated;

-- 2. Une seule insertion directe reste permise : le créateur de la personne
--    aidée qui s'inscrit lui-même principal, déjà entré. C'est ce que font
--    packages/circle et packages/activities juste après avoir créé la fiche.
--    Le créateur lit sa propre fiche (care_recipients_select), la sous-requête
--    voit donc la ligne.
drop policy if exists "circle_members_insert" on public.circle_members;
create policy "circle_members_insert"
  on public.circle_members for insert to authenticated
  with check (
    profile_id = (select auth.uid())
    and role = 'principal'
    and joined_at is not null
    and exists (
      select 1 from public.care_recipients cr
       where cr.id = care_recipient_id
         and cr.created_by = (select auth.uid())
    )
  );

-- 3. Personne ne remplit plus joined_at par l'API. Sinon une ligne en attente
--    restante s'accepterait encore seule : une ligne créée par un simple membre
--    contournerait la règle « seul le principal invite » de circle_invitations,
--    et une ligne en attente `principal` ferait entrer son invité principal,
--    là où le lien fait toujours entrer en `membre`. Le trigger
--    circle_members_guard_joined_at reste en place, sans effet pour l'API.
--    De même, les branches INSERT de circle_members_guard_role et
--    circle_members_guard_phone_shared ne sont plus atteintes par l'API : seule
--    la propre ligne du créateur passe la politique d'insert. Elles restent en
--    défense en profondeur, sans test qui les exerce sur l'insert.
--    accept_circle_invitation (security definer) et les appels serveur sans
--    compte ne passent pas par ce droit.
revoke update (joined_at) on public.circle_members from authenticated;
