-- #117 : le payeur ne révèle pas l'appartenance à un autre cercle.
--
-- À l'insert, le trigger tasks_guard_paid_by (20261205230000) passe avant le
-- with check de tasks_insert. Un compte hors du cercle qui insérait une tâche
-- avec un care_recipient_id et un paid_by connus recevait 23514 si le profil
-- n'était pas du cercle, 42501 s'il en était : il apprenait si ce profil est
-- membre d'un cercle qui n'est pas le sien.
--
-- Le trigger ne vérifie plus le payeur quand l'appelant a un compte et n'est
-- pas du cercle : la RLS refuse, toujours en 42501. Le reste de la fonction ne
-- change pas, triggers compris. Un appel serveur sans compte (seed, Edge
-- Function avec la clé secrète) n'a pas d'auth.uid() et reste vérifié.
--
-- Limite : une fonction security definer passe outre la RLS. Si elle écrivait
-- un payeur au nom d'un appelant hors du cercle, rien ne le vérifierait. Aucune
-- ne le fait aujourd'hui (la tâche d'accompagnement naît sans payeur) ; une
-- future fonction de ce genre vérifie elle-même l'appartenance au cercle.

create or replace function public.tasks_guard_paid_by()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Pas de payeur : rien à vérifier. Passe aussi la mise à null faite par
  -- « on delete set null » quand le profil du payeur disparaît.
  if new.paid_by is null then
    return new;
  end if;

  -- #117 : un appelant hors du cercle n'apprend rien du payeur. La politique
  -- tasks_insert le refuse ensuite en 42501, quel que soit le payeur ; sans ce
  -- test, un payeur hors du cercle donnait 23514 et un payeur membre 42501.
  -- Un update hors du cercle ne touche aucune ligne (tasks_update) et
  -- n'arrive pas jusqu'ici.
  if (select auth.uid()) is not null
     and not public.is_in_circle(new.care_recipient_id) then
    return new;
  end if;

  -- Payeur inchangé sur la même personne aidée : on ne le revérifie pas. Un
  -- membre parti du cercle reste le payeur des dépenses qu'il a réglées.
  if tg_op = 'UPDATE'
     and new.paid_by is not distinct from old.paid_by
     and new.care_recipient_id = old.care_recipient_id then
    return new;
  end if;

  if not exists (
       select 1 from public.circle_members
        where care_recipient_id = new.care_recipient_id
          and profile_id = new.paid_by
          and joined_at is not null
     )
     and not exists (
       select 1 from public.care_recipients
        where id = new.care_recipient_id
          and created_by = new.paid_by
     ) then
    raise exception 'payer must be a member of the circle' using errcode = '23514';
  end if;

  return new;
end;
$$;

-- create or replace garde le propriétaire et les droits ; on les repose quand
-- même, pour que la fonction ne soit jamais appelable directement.
revoke all on function public.tasks_guard_paid_by() from public, anon, authenticated;
