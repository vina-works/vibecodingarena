-- #106 : seul l'aidant principal retire un membre du cercle.
--
-- La politique circle_members_delete (20261205150000) laissait tout membre du
-- cercle, et tout invité, supprimer n'importe quelle ligne. Un membre pouvait
-- retirer le principal puis le réinviter en `membre` : une rétrogradation de
-- fait, qui contournait le garde de rôle (#99, 20261205220000).
--
-- Qui supprime une ligne de circle_members :
-- - le membre lui-même, sur sa propre ligne : il quitte le cercle, ou refuse
--   son invitation ;
-- - le créateur de la personne aidée, ou un membre `principal` qui a accepté
--   (joined_at rempli), sur n'importe quelle ligne du cercle. C'est la règle du
--   garde de rôle.
-- Un appel serveur sans compte (Edge Function avec la clé secrète, seed,
-- migration) ne passe pas par la RLS et n'est pas concerné.

-- La politique ne lit pas circle_members elle-même : une sous-requête sur la
-- table de la politique relancerait sa RLS. La fonction security definer lit
-- la table sans RLS, comme is_in_circle.
create or replace function public.is_circle_principal(target_care_recipient uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.care_recipients
     where id = target_care_recipient
       and created_by = (select auth.uid())
  )
  or exists (
    select 1 from public.circle_members
     where care_recipient_id = target_care_recipient
       and profile_id = (select auth.uid())
       and role = 'principal'
       and joined_at is not null
  );
$$;

revoke all on function public.is_circle_principal(uuid) from public, anon;
grant execute on function public.is_circle_principal(uuid) to authenticated;

drop policy if exists "circle_members_delete" on public.circle_members;
create policy "circle_members_delete"
  on public.circle_members for delete to authenticated
  using (
    profile_id = (select auth.uid())
    or public.is_circle_principal(care_recipient_id)
  );
