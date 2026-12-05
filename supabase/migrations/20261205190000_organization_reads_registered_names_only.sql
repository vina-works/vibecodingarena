-- Une structure ne voit que le nom des personnes aidées inscrites à ses activités (#84).
--
-- Avant, care_recipients_select ouvrait toute la ligne à la structure dès
-- qu'une inscription non refusée existait (is_registered_in_my_org) : date de
-- naissance, centres d'intérêt, EHPAD d'accueil. La RLS filtre des lignes, pas
-- des colonnes, et la famille doit garder la fiche complète : un privilège de
-- colonne ne suffit pas. La structure lit donc le nom par une fonction qui ne
-- rend que l'id et le nom, et la politique perd cette branche.
--
-- Les lectures du cercle et de l'EHPAD d'accueil (ehpad_id = la structure du
-- compte) ne changent pas : une EHPAD lit toujours la fiche de ses résidents.

drop policy if exists "care_recipients_select" on public.care_recipients;
create policy "care_recipients_select"
  on public.care_recipients for select to authenticated
  using (
    created_by = (select auth.uid())
    or public.is_in_circle(id)
    or ehpad_id = public.my_organization_id()
  );

-- Plus aucune politique ne l'utilise. Sans cascade : si un objet en dépendait
-- encore, la migration échouerait au lieu de supprimer une politique en silence.
-- squawk (ban-drop-function) craint un client qui l'appelle encore : aucune app
-- ne l'appelle, ni sur main ni dans les PR web ouvertes. La garder laisserait une
-- fonction morte, appelable par tout compte, qu'une politique future reprendrait.
-- squawk-ignore ban-drop-function
drop function if exists public.is_registered_in_my_org(uuid);

-- Nom des personnes aidées dont une inscription non refusée vise une activité de
-- la structure du compte connecté. Avec p_activity_id, seulement cette activité.
-- Un compte sans structure n'obtient rien : my_organization_id() est vide et
-- l'égalité avec une valeur vide n'est jamais vraie.
-- La politique restrictive registrations_insert_linked_care_recipient garde son
-- rôle : sans elle, une structure inscrirait n'importe qui pour obtenir son nom ici.
create or replace function public.registered_care_recipient_names(p_activity_id uuid default null)
returns table (care_recipient_id uuid, full_name text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct cr.id, cr.full_name
  from public.registrations r
  join public.activities a on a.id = r.activity_id
  join public.care_recipients cr on cr.id = r.care_recipient_id
  where r.status <> 'refusee'
    and a.organization_id = public.my_organization_id()
    and (p_activity_id is null or r.activity_id = p_activity_id);
$$;

revoke all on function public.registered_care_recipient_names(uuid) from public, anon;
grant execute on function public.registered_care_recipient_names(uuid) to authenticated;
