-- Messages du cercle, suite de 20261207130700 : deux décisions d'Antoine
-- (6 décembre).
--
-- 1. « Robert peut toujours répondre » : le compte Aîné lié écrit au fil de SA
--    personne aidée (my_care_recipient_id), toujours en son nom (author_id reste
--    posé par la base). Il ne modifie ni ne supprime rien, comme le cercle.
-- 2. « Seul l'espace famille peut avoir des discussions qu'entre aidants » : un
--    message porte caregivers_only. Vrai, il n'est lu que par le cercle
--    (is_in_circle) : jamais par le compte Aîné, ni dans la table ni par
--    list_circle_messages, et le compte Aîné ne peut pas en écrire.
--
-- La porte « sans accès actif » (#260) ne change pas : la politique restrictive
-- circle_messages_require_active_access vaut pour le compte Aîné comme pour le
-- cercle, comme sur les autres données de la personne aidée. L'accès suit
-- l'abonnement de la fiche, pas le compte qui écrit.

alter table public.circle_messages
  add column if not exists caregivers_only boolean not null default false;

grant insert (caregivers_only) on public.circle_messages to authenticated;

drop policy if exists "circle_messages_select" on public.circle_messages;
create policy "circle_messages_select"
  on public.circle_messages for select to authenticated
  using (
    (public.is_in_circle(care_recipient_id) or care_recipient_id = (select public.my_care_recipient_id()))
    and (not caregivers_only or care_recipient_id is distinct from (select public.my_care_recipient_id()))
  );

drop policy if exists "circle_messages_insert" on public.circle_messages;
create policy "circle_messages_insert"
  on public.circle_messages for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and (
      public.is_in_circle(care_recipient_id)
      or care_recipient_id = (select public.my_care_recipient_id())
    )
    and (not caregivers_only or care_recipient_id is distinct from (select public.my_care_recipient_id()))
  );

-- Le type de retour change (caregivers_only) : il faut supprimer la fonction.
-- Suppression et création tiennent dans la transaction de la migration :
-- vca_messages (#397), qui l'appelle, ne la voit jamais absente.
-- squawk-ignore ban-drop-function
drop function if exists public.list_circle_messages(uuid, integer);

-- Même lecture que la version d'avant, avec deux ajouts :
-- - caregivers_only, et le filtre qui cache ces messages au compte Aîné ;
-- - le nom d'un message du compte Aîné. Ce compte est créé sans pseudo ni nom
--   complet (create-elder-account) : sans nom complet sur son profil, on rend
--   celui de la fiche (care_recipients.full_name), seulement tant que le compte
--   est lié à la fiche du fil. Le lecteur voit déjà cette fiche (cercle ou
--   compte Aîné lui-même) : aucun nom ne sort du cercle.
create function public.list_circle_messages(
  p_care_recipient_id uuid,
  p_limit integer default 200
)
returns table (
  id uuid,
  care_recipient_id uuid,
  author_id uuid,
  author_display_name text,
  author_full_name text,
  author_photo_path text,
  body text,
  caregivers_only boolean,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, m.care_recipient_id, m.author_id,
         p.display_name, coalesce(p.full_name, cr.full_name), p.photo_path,
         m.body, m.caregivers_only, m.created_at
  from public.circle_messages m
  join public.profiles p on p.id = m.author_id
  left join public.care_recipients cr
    on cr.id = m.care_recipient_id and cr.account_id = m.author_id
  where m.care_recipient_id = p_care_recipient_id
    and (
      public.is_in_circle(p_care_recipient_id)
      or p_care_recipient_id = (select public.my_care_recipient_id())
    )
    and (not m.caregivers_only or p_care_recipient_id is distinct from (select public.my_care_recipient_id()))
    and public.has_active_access(p_care_recipient_id)
  order by m.created_at desc, m.id desc
  limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

revoke all on function public.list_circle_messages(uuid, integer) from public, anon;
grant execute on function public.list_circle_messages(uuid, integer) to authenticated;
