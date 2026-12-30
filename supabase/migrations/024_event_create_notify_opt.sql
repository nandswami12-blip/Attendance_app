-- ============================================================================
-- Migration 024: Optional `p_notify_members` flag on `create_event_record`
-- NAND KISHOR MANDAL LOYADHAM
--
-- Backward-compatible: defaults `p_notify_members` to `true`, so 6-arg callers
-- continue working while Admins can toggle notifications Off for past/test
-- events when creating events.
-- ============================================================================

drop function if exists public.create_event_record(text, text, text, text, text, text);
drop function if exists public.create_event_record(text, text, text, text, text, text, boolean);

create or replace function public.create_event_record(
  p_name text,
  p_date text,
  p_time text,
  p_venue text,
  p_description text,
  p_vibhag text default 'A',
  p_notify_members boolean default true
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
    pg_catalog.jsonb_build_object(
      'name', p_name,
      'date', p_date,
      'venue', p_venue,
      'vibhag', v_vibhag,
      'notifyMembers', coalesce(p_notify_members, true)
    )
  );

  if coalesce(p_notify_members, true) then
    insert into public.app_notifications (title, body, event_id, created_by)
    values (
      '[' || v_vibhag || '] New Event: ' || p_name,
      p_date || ' • ' || p_time || ' at ' || p_venue,
      v_id,
      auth.uid()
    );

    perform public.enqueue_event_chat_notifications(v_id, 'event_new', 'v1');
  end if;

  return v_id;
end;
$$;

revoke all on function public.create_event_record(text, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.create_event_record(text, text, text, text, text, text, boolean) to authenticated;
