-- Durcissement des helpers RLS (#158, #260).
--
-- 1. shares_circle_with(target_profile uuid) (20261205150000) : vérifiée
--    conforme. Elle exige déjà joined_at is not null ou created_by pour
--    chacun des deux comptes, en cohérence avec profiles_select_circle et
--    can_read_profile_photo. Aucune modification SQL requise, couverte par
--    supabase/tests/database/rls_helpers_hardening.test.sql.
--
-- 2. mark_registration_attendance : alignée sur
--    registrations_require_active_access (20261206180000_block_without_active_access.sql).
--    La fonction étant security definer, elle contournait la politique
--    restrictive de public.registrations : un membre du cercle ou le compte
--    Aîné lié pouvait pointer via sa propre structure sur un foyer bloqué par
--    #260. Une structure externe garde son droit de pointage.

create or replace function public.mark_registration_attendance(
  p_registration_id uuid,
  p_attendance text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
  v_note text;
begin
  if caller is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if p_attendance is null or p_attendance not in ('venu', 'pas_venu') then
    raise exception 'invalid attendance value' using errcode = '22023';
  end if;

  v_note := nullif(trim(coalesce(p_note, '')), '');
  if v_note is not null and char_length(v_note) > 500 then
    raise exception 'attendance note too long' using errcode = '22023';
  end if;

  perform 1
    from public.registrations r
    join public.activities a on a.id = r.activity_id
    where r.id = p_registration_id
      and r.status <> 'refusee'
      and a.organization_id = public.my_organization_id()
      and (
        public.has_active_access(r.care_recipient_id)
        or (
          not public.is_in_circle(r.care_recipient_id)
          and r.care_recipient_id is distinct from public.my_care_recipient_id()
        )
      );

  if not found then
    raise exception 'not allowed to mark attendance for this registration' using errcode = '42501';
  end if;

  update public.registrations
    set attendance = p_attendance,
        attendance_note = v_note
    where id = p_registration_id;
end;
$$;

revoke all on function public.mark_registration_attendance(uuid, text, text) from public, anon;
grant execute on function public.mark_registration_attendance(uuid, text, text) to authenticated;
