-- ============================================================================
-- Migration 005: Phase 4 Automatic Notifications & Push Token Management
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive & backward-compatible migration:
-- - Adds user_push_tokens table + RLS + upsert/remove RPCs for FCM tokens.
-- - Updates update_event_record to skip notifications when only irrelevant
--   fields change, and to cancel pending absent reminders if event cancelled.
-- - Ensures enqueue_absent_chat_reminders skips cancelled events.
-- - Never blocks or rolls back attendance saving.
-- ============================================================================

-- 1. Push Tokens Table (FCM Device Registration)
create table if not exists public.user_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android' check (platform in ('android', 'ios', 'web')),
  notifications_enabled boolean not null default true,
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now()
);

create index if not exists idx_user_push_tokens_user_enabled
  on public.user_push_tokens (user_id, notifications_enabled);

alter table public.user_push_tokens enable row level security;

drop policy if exists "user_push_tokens_self_select" on public.user_push_tokens;
create policy "user_push_tokens_self_select" on public.user_push_tokens
for select using (user_id = auth.uid());

drop policy if exists "user_push_tokens_self_insert" on public.user_push_tokens;
create policy "user_push_tokens_self_insert" on public.user_push_tokens
for insert with check (user_id = auth.uid());

drop policy if exists "user_push_tokens_self_update" on public.user_push_tokens;
create policy "user_push_tokens_self_update" on public.user_push_tokens
for update using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists "user_push_tokens_self_delete" on public.user_push_tokens;
create policy "user_push_tokens_self_delete" on public.user_push_tokens
for delete using (user_id = auth.uid());

-- 2. Secure Push Token RPCs
create or replace function public.upsert_push_token(
  p_token text,
  p_platform text default 'android',
  p_enabled boolean default true
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := trim(coalesce(p_token, ''));
  v_platform text := lower(trim(coalesce(p_platform, 'android')));
begin
  if v_uid is null then
    raise exception 'Unauthenticated';
  end if;
  if length(v_token) < 10 then
    raise exception 'Invalid push token';
  end if;
  if v_platform not in ('android', 'ios', 'web') then
    v_platform := 'android';
  end if;

  insert into public.user_push_tokens (user_id, token, platform, notifications_enabled, updated_at)
  values (v_uid, v_token, v_platform, coalesce(p_enabled, true), pg_catalog.now())
  on conflict (token) do update set
    user_id = v_uid,
    platform = excluded.platform,
    notifications_enabled = excluded.notifications_enabled,
    updated_at = pg_catalog.now();
end;
$$;

create or replace function public.remove_push_token(
  p_token text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := trim(coalesce(p_token, ''));
begin
  if v_uid is null or length(v_token) = 0 then
    return;
  end if;

  delete from public.user_push_tokens
  where user_id = v_uid
    and token = v_token;
end;
$$;

revoke all on function public.upsert_push_token(text, text, boolean) from public, anon;
grant execute on function public.upsert_push_token(text, text, boolean) to authenticated;

revoke all on function public.remove_push_token(text) from public, anon;
grant execute on function public.remove_push_token(text) to authenticated;

-- 3. Refine update_event_record:
--    - Only enqueue chat update/cancel notifications when important fields
--      (name, event_date, event_time, venue, or cancellation) actually change.
--    - Changing status from planned to completed alone does NOT trigger event_update.
--    - Cancel pending/failed absent reminders if event is cancelled.
create or replace function public.update_event_record(
  p_event_id uuid, p_name text, p_date text, p_time text, p_venue text, p_description text, p_status text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_perm text := case when p_status = 'cancelled' then 'can_cancel_event' else 'can_edit_event' end;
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
    public.current_user_role(),
    case when p_status = 'cancelled' then 'event_cancelled' else 'event_updated' end,
    'events',
    p_event_id::text,
    v_old,
    pg_catalog.jsonb_build_object('name', p_name, 'status', p_status)
  );

  if p_status = 'cancelled' then
    update public.scheduled_chat_jobs
    set
      status = 'cancelled',
      locked_at = null,
      updated_at = pg_catalog.now()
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

revoke all on function public.update_event_record(uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.update_event_record(uuid, text, text, text, text, text, text) to authenticated;

-- 4. Update enqueue_absent_chat_reminders:
--    - If the event is cancelled, cancel existing pending/failed absent reminders
--      and return 0 immediately without inserting new reminders.
--    - Preserve existing behavior for planned and other eligible events.
create or replace function public.enqueue_absent_chat_reminders(
  p_event_id uuid
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text;
  v_event public.events;
  v_inserted_count integer := 0;
  v_scheduled_at timestamptz;
begin
  v_role := public.current_user_role();
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;

  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_take_attendance')
    or public.has_coadmin_perm('can_prepare_reminders')
  ) then
    raise exception 'Forbidden';
  end if;

  select * into v_event from public.events e where e.id = p_event_id;
  if not found then
    raise exception 'Event not found';
  end if;

  if v_event.status = 'cancelled' then
    update public.scheduled_chat_jobs j
    set
      status = 'cancelled',
      locked_at = null,
      updated_at = pg_catalog.now()
    where j.event_id = v_event.id
      and j.job_type = 'absent_reminder'
      and j.status in ('pending', 'failed');

    return 0;
  end if;

  -- Explicit next-day delivery time: 09:00 AM IST tomorrow
  v_scheduled_at :=
    (((pg_catalog.now() at time zone 'Asia/Kolkata')::date + 1) + time '09:00:00')
    at time zone 'Asia/Kolkata';

  -- Cancel pending/failed reminders for members no longer marked absent
  update public.scheduled_chat_jobs j
  set
    status = 'cancelled',
    locked_at = null,
    updated_at = pg_catalog.now()
  where j.event_id = v_event.id
    and j.job_type = 'absent_reminder'
    and j.status in ('pending', 'failed')
    and not exists (
      select 1
      from public.attendance a
      where a.event_id = v_event.id
        and a.member_id = j.member_id
        and a.status = 'absent'
    );

  insert into public.scheduled_chat_jobs (
    job_type,
    member_id,
    event_id,
    payload,
    status,
    scheduled_for,
    idempotency_key
  )
  select
    'absent_reminder',
    m.id,
    v_event.id,
    pg_catalog.jsonb_build_object(
      'event_name', v_event.name,
      'event_date', v_event.event_date,
      'member_name', m.full_name,
      'language_code', coalesce(us.language_code, 'en')
    ),
    'pending',
    v_scheduled_at,
    'absent_reminder:' || v_event.id::text || ':' || m.id::text
  from public.attendance a
  inner join public.members m
    on m.id = a.member_id
   and m.status = 'active'
  inner join public.users u
    on u.member_id = m.id
   and u.status = 'active'
  left join public.user_settings us
    on us.user_id = u.id
  where a.event_id = v_event.id
    and a.status = 'absent'
  on conflict (idempotency_key) do update
    set
      payload = excluded.payload,
      status = 'pending',
      retry_count = 0,
      scheduled_for = excluded.scheduled_for,
      locked_at = null,
      last_error = null,
      updated_at = pg_catalog.now()
    where public.scheduled_chat_jobs.status = 'cancelled';

  get diagnostics v_inserted_count = row_count;
  return v_inserted_count;
end;
$$;

revoke all on function public.enqueue_absent_chat_reminders(uuid) from public, anon;
grant execute on function public.enqueue_absent_chat_reminders(uuid) to authenticated;
