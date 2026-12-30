-- ============================================================================
-- Migration 008: Vibhag A & Vibhag B Divisions (Separate Co-Admins, Events,
-- Members, Attendance, Reports, and Event Notifications per Vibhag)
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive & backward-compatible migration:
-- - All existing users, members, events, and attendance default to Vibhag 'A'.
-- - Main Admin retains full control over both Vibhag A and Vibhag B.
-- - Co-Admins and Members are scoped to their assigned Vibhag ('A' or 'B').
-- ============================================================================

-- 1. Add vibhag column ('A' | 'B') to users, members, events, and attendance
alter table public.users
  add column if not exists vibhag text not null default 'A'
  check (vibhag in ('A', 'B'));

alter table public.members
  add column if not exists vibhag text not null default 'A'
  check (vibhag in ('A', 'B'));

alter table public.events
  add column if not exists vibhag text not null default 'A'
  check (vibhag in ('A', 'B'));

alter table public.attendance
  add column if not exists vibhag text not null default 'A'
  check (vibhag in ('A', 'B'));

create index if not exists idx_members_vibhag_status
  on public.members (vibhag, status, member_number asc);

create index if not exists idx_events_vibhag_date
  on public.events (vibhag, event_date desc);

create index if not exists idx_attendance_vibhag_date
  on public.attendance (vibhag, event_date desc);

-- 2. Helper function returning current user's assigned vibhag ('A' | 'B')
create or replace function public.current_user_vibhag()
returns text
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $$
  select coalesce((select u.vibhag from public.users u where u.id = auth.uid()), 'A');
$$;

revoke all on function public.current_user_vibhag() from public, anon;
grant execute on function public.current_user_vibhag() to authenticated;

-- 3. Vibhag-aware RLS policies (Main Admin sees all; Co-Admin & Member see their Vibhag)
drop policy if exists "members_read" on public.members;
create policy "members_read" on public.members
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and vibhag = public.current_user_vibhag()
  )
  or (
    public.current_user_member_id() is not null
    and id = public.current_user_member_id()
  )
);

drop policy if exists "events_read" on public.events;
create policy "events_read" on public.events
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() in ('co_admin', 'member')
    and vibhag = public.current_user_vibhag()
  )
);

drop policy if exists "attendance_read" on public.attendance;
create policy "attendance_read" on public.attendance
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and vibhag = public.current_user_vibhag()
    and (
      public.has_coadmin_perm('can_take_attendance')
      or public.has_coadmin_perm('can_view_reports')
      or public.has_coadmin_perm('can_prepare_reminders')
    )
  )
  or (
    public.current_user_member_id() is not null
    and member_id = public.current_user_member_id()
  )
);

-- 4. Update enqueue_event_chat_notifications to target ONLY active members in the event's Vibhag
create or replace function public.enqueue_event_chat_notifications(
  p_event_id uuid,
  p_job_type text default 'event_new',
  p_version_tag text default null
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text;
  v_required_perm text;
  v_event public.events;
  v_inserted_count integer := 0;
  v_tag text;
begin
  if p_job_type is null or p_job_type not in ('event_new', 'event_update', 'event_cancelled') then
    raise exception 'Invalid job_type';
  end if;

  v_role := public.current_user_role();
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;

  v_required_perm := case p_job_type
    when 'event_new' then 'can_create_event'
    when 'event_update' then 'can_edit_event'
    when 'event_cancelled' then 'can_cancel_event'
    else null
  end;

  if v_role = 'co_admin' then
    if v_required_perm is null or not public.has_coadmin_perm(v_required_perm) then
      raise exception 'Forbidden';
    end if;
  end if;

  select * into v_event from public.events e where e.id = p_event_id;
  if not found then
    raise exception 'Event not found';
  end if;

  if v_role = 'co_admin' and v_event.vibhag <> public.current_user_vibhag() then
    raise exception 'Forbidden: event belongs to another Vibhag';
  end if;

  v_tag := coalesce(
    nullif(pg_catalog.btrim(coalesce(p_version_tag, '')), ''),
    pg_catalog.to_char(pg_catalog.clock_timestamp() at time zone 'UTC', 'YYYYMMDDHH24MISSUS')
  );

  insert into public.scheduled_chat_jobs (
    job_type, member_id, event_id, payload, status, scheduled_for, idempotency_key
  )
  select
    p_job_type,
    m.id,
    v_event.id,
    pg_catalog.jsonb_build_object(
      'event_name', v_event.name,
      'event_date', v_event.event_date,
      'event_time', v_event.event_time,
      'venue', v_event.venue,
      'description', v_event.description,
      'event_status', v_event.status,
      'vibhag', v_event.vibhag,
      'is_cancelled', (p_job_type = 'event_cancelled' or v_event.status = 'cancelled'),
      'language_code', coalesce(us.language_code, 'en')
    ),
    'pending',
    pg_catalog.now(),
    p_job_type || ':' || v_event.id::text || ':' || v_tag || ':' || m.id::text
  from public.members m
  inner join public.users u
    on u.member_id = m.id
   and u.status = 'active'
  left join public.user_settings us
    on us.user_id = u.id
  where m.status = 'active'
    and m.vibhag = v_event.vibhag
  on conflict (idempotency_key) do nothing;

  get diagnostics v_inserted_count = row_count;
  return v_inserted_count;
end;
$$;

-- 5. Update create_event_record with p_vibhag ('A' | 'B')
create or replace function public.create_event_record(
  p_name text,
  p_date text,
  p_time text,
  p_venue text,
  p_description text,
  p_vibhag text default 'A'
) returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_id uuid;
  v_role text := public.current_user_role();
  v_vibhag text := upper(trim(coalesce(p_vibhag, 'A')));
begin
  if not public.has_coadmin_perm('can_create_event') then
    raise exception 'Permission denied';
  end if;

  if v_vibhag not in ('A', 'B') then
    v_vibhag := 'A';
  end if;
  if v_role = 'co_admin' then
    v_vibhag := public.current_user_vibhag();
  end if;

  insert into public.events (name, event_date, event_time, venue, description, vibhag, created_by)
  values (p_name, p_date, p_time, p_venue, p_description, v_vibhag, auth.uid())
  returning id into v_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, new_value)
  values (
    auth.uid()::text,
    v_role,
    'event_created',
    'events',
    v_id::text,
    pg_catalog.jsonb_build_object('name', p_name, 'date', p_date, 'venue', p_venue, 'vibhag', v_vibhag)
  );

  insert into public.app_notifications (title, body, event_id, created_by)
  values (
    '[' || v_vibhag || '] New Event: ' || p_name,
    p_date || ' • ' || p_time || ' at ' || p_venue,
    v_id,
    auth.uid()
  );

  perform public.enqueue_event_chat_notifications(v_id, 'event_new', 'v1');

  return v_id;
end;
$$;

-- 6. Update update_event_record (preserving Vibhag isolation)
create or replace function public.update_event_record(
  p_event_id uuid, p_name text, p_date text, p_time text, p_venue text, p_description text, p_status text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_perm text := case when p_status = 'cancelled' then 'can_cancel_event' else 'can_edit_event' end;
  v_role text := public.current_user_role();
  v_old_row public.events%rowtype;
  v_old jsonb;
  v_important_changed boolean := false;
begin
  if not public.has_coadmin_perm(v_perm) then
    raise exception 'Permission denied';
  end if;

  select * into v_old_row from public.events e where e.id = p_event_id;
  if not found then
    raise exception 'Event not found';
  end if;

  if v_role = 'co_admin' and v_old_row.vibhag <> public.current_user_vibhag() then
    raise exception 'Permission denied: event belongs to another Vibhag';
  end if;

  v_old := pg_catalog.to_jsonb(v_old_row);
  v_important_changed := (
    v_old_row.name is distinct from p_name
    or v_old_row.event_date is distinct from p_date
    or v_old_row.event_time is distinct from p_time
    or v_old_row.venue is distinct from p_venue
    or (p_status = 'cancelled' and v_old_row.status is distinct from 'cancelled')
  );

  update public.events
  set name = p_name,
      event_date = p_date,
      event_time = p_time,
      venue = p_venue,
      description = p_description,
      status = p_status,
      updated_at = pg_catalog.now()
  where id = p_event_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, old_value, new_value)
  values (
    auth.uid()::text,
    v_role,
    case when p_status = 'cancelled' then 'event_cancelled' else 'event_updated' end,
    'events',
    p_event_id::text,
    v_old,
    pg_catalog.jsonb_build_object('name', p_name, 'status', p_status)
  );

  if p_status = 'cancelled' then
    update public.scheduled_chat_jobs
    set status = 'cancelled', locked_at = null, updated_at = pg_catalog.now()
    where event_id = p_event_id
      and job_type = 'absent_reminder'
      and status in ('pending', 'failed');
  end if;

  if v_important_changed then
    perform public.enqueue_event_chat_notifications(
      p_event_id,
      case when p_status = 'cancelled' then 'event_cancelled' else 'event_update' end,
      null
    );
  end if;
end;
$$;

-- 7. Update save_event_attendance to scope completion check & records to the event's Vibhag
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

-- 8. Privileges
revoke all on function public.enqueue_event_chat_notifications(uuid, text, text) from public, anon;
grant execute on function public.enqueue_event_chat_notifications(uuid, text, text) to authenticated;

revoke all on function public.create_event_record(text, text, text, text, text, text) from public, anon;
grant execute on function public.create_event_record(text, text, text, text, text, text) to authenticated;

revoke all on function public.update_event_record(uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.update_event_record(uuid, text, text, text, text, text, text) to authenticated;

revoke all on function public.save_event_attendance(uuid, text, text, boolean, jsonb) from public, anon;
grant execute on function public.save_event_attendance(uuid, text, text, boolean, jsonb) to authenticated;
