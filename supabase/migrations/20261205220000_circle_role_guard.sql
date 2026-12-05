-- #99 : le rôle d'un membre du cercle ne change que par l'aidant principal.
--
-- La politique circle_members_update laisse tout membre du cercle (et tout
-- invité, sur sa propre ligne) modifier role. Une politique ne voit pas
-- l'ancienne ligne : comme pour joined_at, un trigger fait la vérification.
--
-- Qui peut poser `principal` à l'insertion, ou changer role à la mise à jour :
-- le créateur de la personne aidée, ou un membre `principal` qui a accepté
-- (joined_at rempli). Un appel serveur sans compte (Edge Function avec la clé
-- secrète, seed, migration) n'a pas d'auth.uid() et n'est pas concerné.

create or replace function public.circle_members_guard_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
begin
  if caller is null then
    return new;
  end if;

  if (tg_op = 'INSERT' and new.role = 'principal')
     or (tg_op = 'UPDATE' and new.role is distinct from old.role) then
    if not exists (
         select 1 from public.care_recipients
          where id = new.care_recipient_id and created_by = caller
       )
       and not exists (
         select 1 from public.circle_members
          where care_recipient_id = new.care_recipient_id
            and profile_id = caller
            and role = 'principal'
            and joined_at is not null
       ) then
      raise exception 'only the principal caregiver can change a role' using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.circle_members_guard_role() from public, anon, authenticated;

drop trigger if exists circle_members_guard_role_insert on public.circle_members;
create trigger circle_members_guard_role_insert
  before insert on public.circle_members
  for each row
  execute function public.circle_members_guard_role();

drop trigger if exists circle_members_guard_role_update on public.circle_members;
create trigger circle_members_guard_role_update
  before update of role on public.circle_members
  for each row
  execute function public.circle_members_guard_role();
