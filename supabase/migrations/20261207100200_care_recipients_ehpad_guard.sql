-- Retrait du droit de mise à jour directe de care_recipients.ehpad_id pour
-- empêcher un membre du cercle de rattacher une fiche à un EHPAD tiers via
-- PATCH /rest/v1/care_recipients (20261205150000_domain_schema_and_rls.sql).
--
-- Le détachement (ehpad_id = null) reste possible via la fonction
-- security definer detach_care_recipient_ehpad() avec accès actif.
-- Note : le rattachement futur à un EHPAD nécessitera une fonction
-- security definer dédiée vérifiant l'accord de la structure.

revoke update (ehpad_id) on public.care_recipients from authenticated;

create or replace function public.detach_care_recipient_ehpad(p_care_recipient_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null
     or not (
       public.is_circle_principal(p_care_recipient_id)
       or public.is_in_circle(p_care_recipient_id)
     ) then
    raise exception 'only a circle member can detach ehpad' using errcode = '42501';
  end if;

  if not public.has_active_access(p_care_recipient_id) then
    raise exception 'ehpad_id cannot change without active access' using errcode = '42501';
  end if;

  update public.care_recipients
     set ehpad_id = null
   where id = p_care_recipient_id
     and ehpad_id is not null;
end;
$$;

revoke all on function public.detach_care_recipient_ehpad(uuid) from public, anon;
grant execute on function public.detach_care_recipient_ehpad(uuid) to authenticated;
