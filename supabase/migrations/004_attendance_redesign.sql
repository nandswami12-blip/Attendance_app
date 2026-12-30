-- ============================================================================
-- Migration 004: Professional Attendance Redesign (Present / Absent / Leave)
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive & backward-compatible migration:
-- - Preserves all existing historical attendance records (including Online/Offline).
-- - Allows new 'present' records with attendance_type = NULL.
-- - Keeps Pending members unmarked (never auto-saved as Absent).
-- - Blocks attendance completion while any active member remains Pending.
-- - Keeps events.status separate from events.attendance_status.
-- - Preserves Main Admin historical edit rules, activity logs, RLS, and
--   subtransaction-isolated absent reminder enqueueing.
-- ============================================================================

-- 1. Allow NULL attendance_type for new 'present' records while preserving
--    historical 'online' / 'offline' values and blocking non-present types.
alter table public.attendance
  drop constraint if exists attendance_attendance_type_check;

alter table public.attendance
  add constraint attendance_attendance_type_check check (
    (status = 'present' and (attendance_type is null or attendance_type in ('online', 'offline')))
    or (status <> 'present' and attendance_type is null)
  );

-- 2. Update save_event_attendance:
--    - Supports Present, Absent, Leave (with optional NULL attendanceType).
--    - Leaves Pending members unmarked (only provided entries are upserted).
--    - Blocks p_mark_completed = true if any active member has no record.
--    - Keeps events.status separate from events.attendance_status.
create or replace function public.save_event_attendance(
  p_event_id uuid, p_event_name text, p_event_date text, p_mark_completed boolean, p_entries jsonb
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_att_status text;
  v_entry jsonb;
  v_status text;
  v_type text;
  v_active_count integer;
  v_marked_count integer;
begin
  if not public.has_coadmin_perm('can_take_attendance') then
    raise exception 'Permission denied';
  end if;

  select e.attendance_status into v_att_status
  from public.events e
  where e.id = p_event_id;

  if v_att_status is null then
    raise exception 'Event not found';
  end if;

  if v_att_status = 'completed' then
    raise exception 'Completed attendance can only be edited by Main Admin';
  end if;

  for v_entry in select * from pg_catalog.jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    v_status := trim(coalesce(v_entry->>'status', ''));
    if v_status not in ('present', 'absent', 'leave') then
      raise exception 'Invalid attendance status: %', v_status;
    end if;

    if v_status = 'present' then
      v_type := nullif(trim(coalesce(v_entry->>'attendanceType', '')), '');
      if v_type is not null and v_type not in ('online', 'offline') then
        raise exception 'Invalid attendance type: %', v_type;
      end if;
    else
      v_type := null;
    end if;

    insert into public.attendance (
      event_id, event_name, event_date, member_id, member_number, member_name,
      status, attendance_type, marked_by
    )
    values (
      p_event_id,
      p_event_name,
      p_event_date,
      (v_entry->>'memberId')::uuid,
      (v_entry->>'memberNumber')::integer,
      v_entry->>'memberName',
      v_status,
      v_type,
      auth.uid()
    )
    on conflict (event_id, member_id) do update set
      status = excluded.status,
      attendance_type = excluded.attendance_type,
      marked_by = auth.uid(),
      marked_at = pg_catalog.now();
  end loop;

  if p_mark_completed then
    select count(*) into v_active_count
    from public.members m
    where m.status = 'active';

    select count(distinct a.member_id) into v_marked_count
    from public.attendance a
    join public.members m on m.id = a.member_id
    where a.event_id = p_event_id
      and m.status = 'active';

    if v_marked_count < v_active_count then
      raise exception 'Cannot complete attendance while % active member(s) remain pending',
        (v_active_count - v_marked_count);
    end if;
  end if;

  update public.events
  set attendance_status = case when p_mark_completed then 'completed' else 'in_progress' end,
      updated_at = pg_catalog.now()
  where id = p_event_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, new_value)
  values (
    auth.uid()::text,
    public.current_user_role(),
    'attendance_marked',
    'events',
    p_event_id::text,
    pg_catalog.jsonb_build_object('markCompleted', p_mark_completed)
  );

  -- Best-effort absent reminder enqueueing in a subtransaction:
  -- A reminder failure rolls back only the subtransaction, NEVER the saved attendance.
  begin
    perform public.enqueue_absent_chat_reminders(p_event_id);
  exception when others then
    raise warning '[save_event_attendance] absent reminder enqueue failed for event %: %',
      p_event_id, sqlerrm;
  end;
end;
$$;

-- 3. Update edit_past_attendance_record:
--    - Remains restricted to Main Admin with mandatory reason and activity log.
--    - Allows Present with NULL attendance_type (does not force 'offline').
create or replace function public.edit_past_attendance_record(
  p_event_id uuid, p_member_id uuid, p_status text, p_attendance_type text, p_reason text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_old jsonb;
  v_status text;
  v_type text;
begin
  if public.current_user_role() <> 'main_admin' then
    raise exception 'Only Main Admin can edit past attendance';
  end if;

  if length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'Reason is required';
  end if;

  v_status := trim(coalesce(p_status, ''));
  if v_status not in ('present', 'absent', 'leave') then
    raise exception 'Invalid attendance status: %', v_status;
  end if;

  if v_status = 'present' then
    v_type := nullif(trim(coalesce(p_attendance_type, '')), '');
    if v_type is not null and v_type not in ('online', 'offline') then
      raise exception 'Invalid attendance type: %', v_type;
    end if;
  else
    v_type := null;
  end if;

  select pg_catalog.jsonb_build_object('status', status, 'attendance_type', attendance_type)
  into v_old
  from public.attendance
  where event_id = p_event_id and member_id = p_member_id;

  if v_old is null then
    raise exception 'Attendance record not found';
  end if;

  update public.attendance
  set status = v_status,
      attendance_type = v_type,
      updated_by = auth.uid(),
      updated_at = pg_catalog.now(),
      edit_reason = trim(p_reason)
  where event_id = p_event_id and member_id = p_member_id;

  insert into public.activity_logs (
    actor_uid, actor_role, action, target_collection, target_id, old_value, new_value, reason
  )
  values (
    auth.uid()::text,
    'main_admin',
    'attendance_edited',
    'attendance',
    p_event_id::text || '_' || p_member_id::text,
    v_old,
    pg_catalog.jsonb_build_object('status', v_status, 'attendance_type', v_type),
    trim(p_reason)
  );
end;
$$;

-- 4. Harden function execution privileges
revoke all on function public.save_event_attendance(uuid, text, text, boolean, jsonb) from public, anon;
grant execute on function public.save_event_attendance(uuid, text, text, boolean, jsonb) to authenticated;

revoke all on function public.edit_past_attendance_record(uuid, uuid, text, text, text) from public, anon;
grant execute on function public.edit_past_attendance_record(uuid, uuid, text, text, text) to authenticated;
