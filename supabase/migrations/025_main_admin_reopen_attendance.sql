-- ============================================================================
-- Migration 025: Allow Main Admin to re-save bulk attendance on completed events
-- NAND KISHOR MANDAL LOYADHAM
--
-- Co-Admins remain strictly blocked from editing completed attendance, while
-- Main Admin can update/re-save bulk attendance if members were added/removed.
-- ============================================================================

create or replace function public.save_event_attendance(
  p_event_id uuid, p_event_name text, p_event_date text, p_mark_completed boolean, p_entries jsonb
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
  v_att_status text;
  v_event_vibhag text;
  v_entry jsonb;
  v_status text;
  v_type text;
  v_active_count integer;
  v_marked_count integer;
begin
  if not public.has_coadmin_perm('can_take_attendance') then
    raise exception 'Permission denied';
  end if;

  select e.attendance_status, e.vibhag
  into v_att_status, v_event_vibhag
  from public.events e
  where e.id = p_event_id;

  if v_att_status is null then
    raise exception 'Event not found';
  end if;

  if v_role = 'co_admin' and v_event_vibhag <> public.current_user_vibhag() then
    raise exception 'Permission denied: event belongs to another Vibhag';
  end if;

  if v_att_status = 'completed' and v_role <> 'main_admin' then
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
      status, attendance_type, vibhag, marked_by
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
      v_event_vibhag,
      auth.uid()
    )
    on conflict (event_id, member_id) do update set
      status = excluded.status,
      attendance_type = excluded.attendance_type,
      vibhag = excluded.vibhag,
      marked_by = auth.uid(),
      marked_at = pg_catalog.now();
  end loop;

  if p_mark_completed then
    select count(*) into v_active_count
    from public.members m
    where m.status = 'active'
      and m.vibhag = v_event_vibhag;

    select count(distinct a.member_id) into v_marked_count
    from public.attendance a
    join public.members m on m.id = a.member_id
    where a.event_id = p_event_id
      and m.status = 'active'
      and m.vibhag = v_event_vibhag;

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
    v_role,
    'attendance_marked',
    'events',
    p_event_id::text,
    pg_catalog.jsonb_build_object('markCompleted', p_mark_completed, 'vibhag', v_event_vibhag)
  );

  begin
    perform public.enqueue_absent_chat_reminders(p_event_id);
  exception when others then
    raise warning '[save_event_attendance] absent reminder enqueue failed for event %: %',
      p_event_id, sqlerrm;
  end;
end;
$$;
