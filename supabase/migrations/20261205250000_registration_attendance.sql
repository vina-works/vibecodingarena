-- Pointage Venu / Pas venu et court message aux familles (#128, WEB-02).
--
-- Pourquoi : selon les planches 12 et 20, l'animateur ou bénévole d'une structure
-- pointe la présence d'un inscrit en un geste et peut joindre un court message.
-- La structure ne doit pas modifier le statut d'accord (proposee/acceptee/refusee)
-- ni le rattachement d'une tâche, et la famille ne doit pas pouvoir modifier
-- la présence. Une RPC dédiée (security definer) encadre donc l'écriture.

-- 1. Colonnes de présence et de message sur public.registrations.
alter table public.registrations
  add column if not exists attendance text check (attendance in ('venu', 'pas_venu'));

alter table public.registrations
  add column if not exists attendance_note text
  check (attendance_note is null or char_length(trim(attendance_note)) between 1 and 500);

-- 2. RPC de pointage réservée au personnel de la structure qui organise l'activité.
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
      and a.organization_id = public.my_organization_id();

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
