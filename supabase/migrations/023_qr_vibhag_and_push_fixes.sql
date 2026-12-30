-- ============================================================================
-- Migration 023: QR Attendance Vibhag Sync + Attendance Vibhag Backfill
-- NAND KISHOR MANDAL LOYADHAM
--
-- Fixes `scan_event_qr_attendance` so rows inserted via Member Self QR Scan
-- record the event's `vibhag` ('A' | 'B'), and backfills any existing
-- `attendance.vibhag` rows to match `events.vibhag`.
-- ============================================================================

update public.attendance a
set vibhag = coalesce(e.vibhag, 'A')
from public.events e
where e.id = a.event_id
  and coalesce(a.vibhag, '') is distinct from coalesce(e.vibhag, 'A');

create or replace function public.scan_event_qr_attendance(
  p_event_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid;
  v_member public.members;
  v_event public.events;
  v_existing_status text;
  v_now timestamptz := pg_catalog.now();
begin
  if v_uid is null then
    raise exception 'Unauthenticated';
  end if;

  if not exists (
    select 1 from public.users u where u.id = v_uid and u.status = 'active'
  ) then
    raise exception 'Account is inactive or not found';
  end if;

  v_member_id := public.current_user_member_id();
  if v_member_id is null then
    select m.id into v_member_id
    from public.members m
    where m.uid = v_uid
    limit 1;
  end if;

  if v_member_id is null then
    raise exception 'No member profile is linked to this account';
  end if;

  select * into v_member
  from public.members m
  where m.id = v_member_id;

  if not found or v_member.status <> 'active' then
    raise exception 'Member profile is inactive';
  end if;

  select * into v_event
  from public.events e
  where e.id = p_event_id
  for update;

  if not found then
    raise exception 'Event not found';
  end if;

  if v_event.status = 'cancelled' then
    raise exception 'Event is cancelled';
  end if;

  if v_event.attendance_status = 'completed' then
    raise exception 'Attendance for this event is already completed';
  end if;

  if coalesce(v_event.vibhag, 'A') <> coalesce(v_member.vibhag, 'A') then
    raise exception 'This event belongs to Vibhag % (your profile is Vibhag %)',
      coalesce(v_event.vibhag, 'A'), coalesce(v_member.vibhag, 'A');
  end if;

  select a.status into v_existing_status
  from public.attendance a
  where a.event_id = p_event_id
    and a.member_id = v_member_id;

  if v_existing_status = 'present' then
    return pg_catalog.jsonb_build_object(
      'status', 'already_present',
      'event_id', v_event.id,
      'event_name', v_event.name,
      'event_date', v_event.event_date,
      'event_time', v_event.event_time,
      'member_name', v_member.full_name,
      'member_number', v_member.member_number
    );
  end if;

  insert into public.attendance (
    event_id,
    event_name,
    event_date,
    member_id,
    member_number,
    member_name,
    status,
    attendance_type,
    vibhag,
    marked_by,
    marked_at
  )
  values (
    v_event.id,
    v_event.name,
    v_event.event_date,
    v_member.id,
    v_member.member_number,
    v_member.full_name,
    'present',
    'offline',
    coalesce(v_event.vibhag, 'A'),
    v_uid,
    v_now
  )
  on conflict (event_id, member_id) do update set
    status = 'present',
    attendance_type = 'offline',
    vibhag = coalesce(v_event.vibhag, 'A'),
    marked_by = v_uid,
    marked_at = v_now;

  if coalesce(v_event.attendance_status, 'not_started') in ('not_started', 'pending') then
    update public.events
    set attendance_status = 'in_progress',
        updated_at = v_now
    where id = v_event.id;
  end if;

  return pg_catalog.jsonb_build_object(
    'status', 'marked_present',
    'event_id', v_event.id,
    'event_name', v_event.name,
    'event_date', v_event.event_date,
    'event_time', v_event.event_time,
    'member_name', v_member.full_name,
    'member_number', v_member.member_number
  );
end;
$$;
