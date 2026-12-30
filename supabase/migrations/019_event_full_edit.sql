-- ============================================================================
-- Migration 019: Full Editing of Upcoming & Past Events (Name, Date, Time,
--                Venue, Description, Status, Vibhag, Banner Photo, & Gallery)
-- NAND KISHOR MANDAL LOYADHAM
-- ============================================================================

drop function if exists public.update_event_record(uuid, text, text, text, text, text, text);
drop function if exists public.update_event_record(uuid, text, text, text, text, text, text, text, boolean);

create or replace function public.update_event_record(
  p_event_id uuid,
  p_name text,
  p_date text,
  p_time text,
  p_venue text,
  p_description text,
  p_status text,
  p_vibhag text default null,
  p_notify_members boolean default true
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
  v_next_vibhag text;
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

  if v_role = 'main_admin' and upper(trim(coalesce(p_vibhag, ''))) in ('A', 'B') then
    v_next_vibhag := upper(trim(p_vibhag));
  else
    v_next_vibhag := coalesce(v_old_row.vibhag, 'A');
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
      vibhag = v_next_vibhag,
      updated_at = pg_catalog.now()
  where id = p_event_id;

  -- Keep past/completed attendance records in sync with edited event details
  update public.attendance
  set event_name = p_name,
      event_date = p_date,
      vibhag = v_next_vibhag
  where event_id = p_event_id
    and (
      event_name is distinct from p_name
      or event_date is distinct from p_date
      or vibhag is distinct from v_next_vibhag
    );

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, old_value, new_value)
  values (
    auth.uid()::text,
    v_role,
    case when p_status = 'cancelled' then 'event_cancelled' else 'event_updated' end,
    'events',
    p_event_id::text,
    v_old,
    pg_catalog.jsonb_build_object(
      'name', p_name,
      'date', p_date,
      'time', p_time,
      'venue', p_venue,
      'status', p_status,
      'vibhag', v_next_vibhag
    )
  );

  if p_status = 'cancelled' then
    update public.scheduled_chat_jobs
    set status = 'cancelled', locked_at = null, updated_at = pg_catalog.now()
    where event_id = p_event_id
      and job_type = 'absent_reminder'
      and status in ('pending', 'failed');
  end if;

  if coalesce(p_notify_members, true) and v_important_changed then
    perform public.enqueue_event_chat_notifications(
      p_event_id,
      case when p_status = 'cancelled' then 'event_cancelled' else 'event_update' end,
      null
    );
  end if;
end;
$$;

revoke all on function public.update_event_record(uuid, text, text, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.update_event_record(uuid, text, text, text, text, text, text, text, boolean) to authenticated;

-- Allow Main Admin / Event Co-Admin to rename or delete event gallery photos
create or replace function public.rename_gallery_photo(
  p_photo_id uuid,
  p_title text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
begin
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;
  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_edit_event')
    or public.has_coadmin_perm('can_create_event')
  ) then
    raise exception 'Forbidden';
  end if;

  update public.gallery_photos
  set title = coalesce(nullif(btrim(p_title), ''), title)
  where id = p_photo_id;
end;
$$;

create or replace function public.delete_event_gallery_photo(
  p_photo_id uuid
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
begin
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;
  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_edit_event')
    or public.has_coadmin_perm('can_create_event')
  ) then
    raise exception 'Forbidden';
  end if;

  delete from public.gallery_photos where id = p_photo_id;
end;
$$;

revoke all on function public.rename_gallery_photo(uuid, text) from public, anon;
grant execute on function public.rename_gallery_photo(uuid, text) to authenticated;

revoke all on function public.delete_event_gallery_photo(uuid) from public, anon;
grant execute on function public.delete_event_gallery_photo(uuid) to authenticated;
