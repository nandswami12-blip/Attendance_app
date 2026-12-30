-- ============================================================================
-- Migration 011: Permanent Event Deletion (Main Admin Only)
-- Allows deleting mistaken or test events permanently along with cascaded
-- attendance, scheduled chat jobs, app notifications, and event photos.
-- ============================================================================

create or replace function public.delete_event_record(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_event record;
begin
  if public.current_user_role() is distinct from 'main_admin' then
    raise exception 'Forbidden: Main Admin only';
  end if;

  select id, name, event_date, status, coalesce(vibhag, 'A') as vibhag
  into v_event
  from public.events
  where id = p_event_id
  for update;

  if not found then
    raise exception 'Event not found';
  end if;

  delete from public.scheduled_chat_jobs where event_id = p_event_id;
  delete from public.app_notifications where event_id = p_event_id;
  delete from public.events where id = p_event_id;

  insert into public.activity_logs (
    actor_uid,
    actor_role,
    action,
    target_collection,
    target_id,
    old_value
  )
  values (
    auth.uid(),
    'main_admin',
    'event_deleted_permanently',
    'events',
    p_event_id,
    jsonb_build_object(
      'name', v_event.name,
      'date', v_event.event_date,
      'status', v_event.status,
      'vibhag', v_event.vibhag
    )
  );
end;
$$;

revoke all on function public.delete_event_record(uuid) from public, anon;
grant execute on function public.delete_event_record(uuid) to authenticated;
