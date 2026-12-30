-- ============================================================================
-- Migration 002: Private In-App Chat System (Hardened & Atomic)
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive migration only. Preserves existing tables, WhatsApp module, and
-- existing Co-Admin permissions.
-- ============================================================================

-- 1. Extend Co-Admin granular permissions for Private In-App Chat
alter table public.roles_permissions
  add column if not exists can_view_member_chats boolean not null default false,
  add column if not exists can_reply_to_member_chats boolean not null default false,
  add column if not exists can_send_chat_broadcast boolean not null default false;

-- 2. Private 1-to-1 Conversations (strictly one conversation per Member)
create table if not exists public.chat_conversations (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null unique references public.members(id) on delete cascade,
  member_unread_count integer not null default 0 check (member_unread_count >= 0),
  admin_unread_count integer not null default 0 check (admin_unread_count >= 0),
  last_message_at timestamptz,
  last_message_preview text,
  last_sender_role text check (
    last_sender_role is null
    or last_sender_role in ('main_admin', 'co_admin', 'member', 'system')
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 3. Broadcast Batch Audit Table (Admin-only; Members never see this table)
create table if not exists public.chat_broadcasts (
  id uuid primary key default gen_random_uuid(),
  sender_user_id uuid not null references public.users(id) on delete restrict,
  sender_role text not null check (sender_role in ('main_admin', 'co_admin')),
  title text,
  message_text text not null check (length(trim(message_text)) > 0),
  target_mode text not null check (target_mode in ('all_active', 'selected_members')),
  recipient_count integer not null default 0 check (recipient_count >= 0),
  idempotency_key text unique,
  created_at timestamptz not null default now()
);

-- 4. Private Chat Messages
create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.chat_conversations(id) on delete cascade,
  sender_user_id uuid references public.users(id) on delete set null,
  sender_role text not null check (sender_role in ('main_admin', 'co_admin', 'member', 'system')),
  sender_name text,
  message_text text not null check (length(trim(message_text)) > 0),
  message_type text not null default 'text' check (
    message_type in ('text', 'broadcast', 'event_new', 'event_update', 'event_cancelled', 'absent_reminder', 'system')
  ),
  broadcast_batch_id uuid references public.chat_broadcasts(id) on delete set null,
  event_id uuid references public.events(id) on delete set null,
  idempotency_key text unique,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- 5. Server-side Scheduled Chat Job Queue (for event & absent reminders)
create table if not exists public.scheduled_chat_jobs (
  id uuid primary key default gen_random_uuid(),
  job_type text not null check (job_type in ('event_new', 'event_update', 'event_cancelled', 'absent_reminder')),
  member_id uuid not null references public.members(id) on delete cascade,
  event_id uuid references public.events(id) on delete set null,
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (
    status in ('pending', 'processing', 'sent', 'failed', 'dead_letter', 'cancelled')
  ),
  retry_count integer not null default 0 check (retry_count >= 0),
  max_retries integer not null default 3 check (max_retries > 0),
  scheduled_for timestamptz not null,
  locked_at timestamptz,
  sent_at timestamptz,
  last_error text,
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 6. Indexes
create index if not exists idx_chat_conversations_last_msg
  on public.chat_conversations (last_message_at desc nulls last);

create index if not exists idx_chat_messages_conv_created
  on public.chat_messages (conversation_id, created_at asc);

create index if not exists idx_chat_messages_unread
  on public.chat_messages (conversation_id, read_at)
  where read_at is null;

create index if not exists idx_chat_messages_broadcast
  on public.chat_messages (broadcast_batch_id)
  where broadcast_batch_id is not null;

create index if not exists idx_scheduled_chat_jobs_due
  on public.scheduled_chat_jobs (status, scheduled_for)
  where status in ('pending', 'failed', 'processing');

-- 7. Enable Row Level Security & Restrict Direct Client Writes
-- All mutations MUST go through SECURITY DEFINER RPCs or Edge Functions.
alter table public.chat_conversations enable row level security;
alter table public.chat_broadcasts enable row level security;
alter table public.chat_messages enable row level security;
alter table public.scheduled_chat_jobs enable row level security;

revoke all on public.chat_conversations from public, anon, authenticated;
revoke all on public.chat_broadcasts from public, anon, authenticated;
revoke all on public.chat_messages from public, anon, authenticated;
revoke all on public.scheduled_chat_jobs from public, anon, authenticated;

grant select on public.chat_conversations to authenticated;
grant select on public.chat_broadcasts to authenticated;
grant select on public.chat_messages to authenticated;
grant select on public.scheduled_chat_jobs to authenticated;

-- 8. RLS Policies (SELECT only; zero direct INSERT/UPDATE/DELETE policies)

-- 8a. chat_conversations: Co-Admin with can_view_member_chats OR can_reply_to_member_chats can view
drop policy if exists chat_conversations_insert on public.chat_conversations;
drop policy if exists chat_conversations_update on public.chat_conversations;
drop policy if exists chat_conversations_select on public.chat_conversations;
create policy chat_conversations_select on public.chat_conversations
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    )
  )
  or (
    public.current_user_role() = 'member'
    and member_id = public.current_user_member_id()
  )
);

-- 8b. chat_messages: Co-Admin with can_view_member_chats OR can_reply_to_member_chats can view
drop policy if exists chat_messages_insert on public.chat_messages;
drop policy if exists chat_messages_select on public.chat_messages;
create policy chat_messages_select on public.chat_messages
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    )
  )
  or (
    public.current_user_role() = 'member'
    and exists (
      select 1
      from public.chat_conversations c
      where c.id = chat_messages.conversation_id
        and c.member_id = public.current_user_member_id()
    )
  )
);

-- 8c. chat_broadcasts: Main Admin or Co-Admin with can_send_chat_broadcast ONLY
drop policy if exists chat_broadcasts_insert on public.chat_broadcasts;
drop policy if exists chat_broadcasts_select on public.chat_broadcasts;
create policy chat_broadcasts_select on public.chat_broadcasts
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and public.has_coadmin_perm('can_send_chat_broadcast')
  )
);

-- 8d. scheduled_chat_jobs: Main Admin ONLY
drop policy if exists scheduled_chat_jobs_select on public.scheduled_chat_jobs;
create policy scheduled_chat_jobs_select on public.scheduled_chat_jobs
for select using (
  public.current_user_role() = 'main_admin'
);

-- 9. SECURITY DEFINER Functions (hardened search_path = pg_catalog, pg_temp)

-- 9a. Get or create the single private conversation for a member
create or replace function public.get_or_create_member_conversation(
  p_member_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text;
  v_target_member_id uuid;
  v_conv_id uuid;
begin
  v_role := public.current_user_role();

  if v_role = 'member' then
    v_target_member_id := public.current_user_member_id();
    if v_target_member_id is null then
      raise exception 'Member profile is not linked to this account';
    end if;
    if p_member_id is not null and p_member_id <> v_target_member_id then
      raise exception 'Forbidden: members can only access their own conversation';
    end if;
  elsif v_role = 'main_admin' then
    v_target_member_id := p_member_id;
  elsif v_role = 'co_admin' then
    if not (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    ) then
      raise exception 'Forbidden: missing chat permission';
    end if;
    v_target_member_id := p_member_id;
  else
    raise exception 'Unauthorized';
  end if;

  if v_target_member_id is null then
    raise exception 'member_id is required';
  end if;

  insert into public.chat_conversations (member_id)
  values (v_target_member_id)
  on conflict (member_id) do nothing;

  select c.id
  into v_conv_id
  from public.chat_conversations c
  where c.member_id = v_target_member_id;

  return v_conv_id;
end;
$$;

-- 9b. Send a private message
-- Authorization is enforced BEFORE idempotency lookup, and idempotency
-- matches both conversation_id and sender_user_id.
create or replace function public.send_private_chat_message(
  p_conversation_id uuid,
  p_message_text text,
  p_idempotency_key text default null
)
returns public.chat_messages
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid;
  v_role text;
  v_caller_member_id uuid;
  v_sender_name text;
  v_conv public.chat_conversations;
  v_existing public.chat_messages;
  v_inserted public.chat_messages;
  v_clean_text text;
  v_preview text;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Unauthorized';
  end if;

  v_role := public.current_user_role();
  if v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    raise exception 'Unauthorized role';
  end if;

  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    raise exception 'Message text cannot be empty';
  end if;

  select *
  into v_conv
  from public.chat_conversations c
  where c.id = p_conversation_id
  for update;

  if not found then
    raise exception 'Conversation not found';
  end if;

  -- Enforce conversation authorization before idempotency check
  if v_role = 'member' then
    v_caller_member_id := public.current_user_member_id();
    if v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id then
      raise exception 'Forbidden: cannot send message to another member conversation';
    end if;
  elsif v_role = 'co_admin' then
    if not public.has_coadmin_perm('can_reply_to_member_chats') then
      raise exception 'Forbidden: missing can_reply_to_member_chats permission';
    end if;
  end if;

  if p_idempotency_key is not null then
    select *
    into v_existing
    from public.chat_messages m
    where m.idempotency_key = p_idempotency_key
      and m.conversation_id = p_conversation_id
      and m.sender_user_id = v_uid
    limit 1;

    if found then
      return v_existing;
    end if;
  end if;

  select u.name
  into v_sender_name
  from public.users u
  where u.id = v_uid;

  insert into public.chat_messages (
    conversation_id,
    sender_user_id,
    sender_role,
    sender_name,
    message_text,
    message_type,
    idempotency_key
  )
  values (
    p_conversation_id,
    v_uid,
    v_role,
    coalesce(v_sender_name, v_role),
    v_clean_text,
    'text',
    p_idempotency_key
  )
  returning * into v_inserted;

  v_preview := pg_catalog.left(v_clean_text, 120);

  update public.chat_conversations
  set
    last_message_at = v_inserted.created_at,
    last_message_preview = v_preview,
    last_sender_role = v_role,
    member_unread_count = case
      when v_role in ('main_admin', 'co_admin') then member_unread_count + 1
      else member_unread_count
    end,
    admin_unread_count = case
      when v_role = 'member' then admin_unread_count + 1
      else admin_unread_count
    end,
    updated_at = pg_catalog.now()
  where id = p_conversation_id;

  return v_inserted;
end;
$$;

-- 9c. Mark messages in a conversation as read for the current caller's side
create or replace function public.mark_conversation_read(
  p_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text;
  v_caller_member_id uuid;
  v_conv public.chat_conversations;
begin
  v_role := public.current_user_role();
  if v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    raise exception 'Unauthorized';
  end if;

  select *
  into v_conv
  from public.chat_conversations c
  where c.id = p_conversation_id
  for update;

  if not found then
    return;
  end if;

  if v_role = 'member' then
    v_caller_member_id := public.current_user_member_id();
    if v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id then
      raise exception 'Forbidden';
    end if;

    update public.chat_messages
    set read_at = pg_catalog.now()
    where conversation_id = p_conversation_id
      and sender_role <> 'member'
      and read_at is null;

    update public.chat_conversations
    set member_unread_count = 0, updated_at = pg_catalog.now()
    where id = p_conversation_id;
  else
    if v_role = 'co_admin' and not (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    ) then
      raise exception 'Forbidden';
    end if;

    update public.chat_messages
    set read_at = pg_catalog.now()
    where conversation_id = p_conversation_id
      and sender_role = 'member'
      and read_at is null;

    update public.chat_conversations
    set admin_unread_count = 0, updated_at = pg_catalog.now()
    where id = p_conversation_id;
  end if;
end;
$$;

-- 9d. Private 1-to-1 Broadcast (creates individual messages in each Member's private chat)
create or replace function public.send_chat_broadcast(
  p_message_text text,
  p_member_ids uuid[] default null,
  p_title text default null,
  p_idempotency_key text default null
)
returns public.chat_broadcasts
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid;
  v_role text;
  v_caller_member_id uuid;
  v_sender_name text;
  v_clean_text text;
  v_existing public.chat_broadcasts;
  v_broadcast public.chat_broadcasts;
  v_target_mode text;
  v_member record;
  v_conv_id uuid;
  v_inserted_msg_id uuid;
  v_count integer := 0;
  v_msg_key text;
  v_now timestamptz := pg_catalog.now();
begin
  v_uid := auth.uid();
  v_role := public.current_user_role();

  if v_uid is null or v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden: admin access required';
  end if;

  if v_role = 'co_admin' and not public.has_coadmin_perm('can_send_chat_broadcast') then
    raise exception 'Forbidden: missing can_send_chat_broadcast permission';
  end if;

  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    raise exception 'Broadcast message cannot be empty';
  end if;

  if p_idempotency_key is not null then
    select *
    into v_existing
    from public.chat_broadcasts b
    where b.idempotency_key = p_idempotency_key
      and b.sender_user_id = v_uid
    limit 1;

    if found then
      return v_existing;
    end if;
  end if;

  select u.name
  into v_sender_name
  from public.users u
  where u.id = v_uid;

  v_target_mode := case
    when p_member_ids is not null and pg_catalog.array_length(p_member_ids, 1) > 0 then 'selected_members'
    else 'all_active'
  end;

  if v_target_mode = 'selected_members' then
    if not exists (
      select 1
      from public.members m
      where m.status = 'active'
        and m.id = any(p_member_ids)
    ) then
      raise exception 'No valid active members selected for broadcast';
    end if;
  end if;

  insert into public.chat_broadcasts (
    sender_user_id,
    sender_role,
    title,
    message_text,
    target_mode,
    recipient_count,
    idempotency_key
  )
  values (
    v_uid,
    v_role,
    nullif(pg_catalog.btrim(coalesce(p_title, '')), ''),
    v_clean_text,
    v_target_mode,
    0,
    p_idempotency_key
  )
  returning * into v_broadcast;

  for v_member in
    select m.id
    from public.members m
    where m.status = 'active'
      and (
        v_target_mode = 'all_active'
        or m.id = any(p_member_ids)
      )
  loop
    insert into public.chat_conversations (member_id)
    values (v_member.id)
    on conflict (member_id) do nothing;

    select c.id
    into v_conv_id
    from public.chat_conversations c
    where c.member_id = v_member.id
    for update;

    v_msg_key := case
      when p_idempotency_key is not null then p_idempotency_key || ':' || v_member.id::text
      else v_broadcast.id::text || ':' || v_member.id::text
    end;

    v_inserted_msg_id := null;
    insert into public.chat_messages (
      conversation_id,
      sender_user_id,
      sender_role,
      sender_name,
      message_text,
      message_type,
      broadcast_batch_id,
      idempotency_key
    )
    values (
      v_conv_id,
      v_uid,
      v_role,
      coalesce(v_sender_name, v_role),
      v_clean_text,
      'broadcast',
      v_broadcast.id,
      v_msg_key
    )
    on conflict (idempotency_key) do nothing
    returning id into v_inserted_msg_id;

    if v_inserted_msg_id is not null then
      update public.chat_conversations
      set
        last_message_at = v_now,
        last_message_preview = pg_catalog.left(v_clean_text, 120),
        last_sender_role = v_role,
        member_unread_count = member_unread_count + 1,
        updated_at = v_now
      where id = v_conv_id;

      v_count := v_count + 1;
    end if;
  end loop;

  update public.chat_broadcasts
  set recipient_count = v_count
  where id = v_broadcast.id
  returning * into v_broadcast;

  return v_broadcast;
end;
$$;

-- 9e. Enqueue automatic event chat notifications (immediate queue for active linked members)
-- Uses microsecond clock_timestamp() for event_update version tags so two updates
-- in the same second never collide, while preserving explicit p_version_tag retries.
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

  if v_role = 'co_admin' then
    v_required_perm := case p_job_type
      when 'event_new' then 'can_create_event'
      when 'event_update' then 'can_edit_event'
      when 'event_cancelled' then 'can_cancel_event'
      else null
    end;

    if v_required_perm is null or not coalesce(public.has_coadmin_perm(v_required_perm), false) then
      raise exception 'Forbidden: missing % permission', coalesce(v_required_perm, 'required');
    end if;
  end if;

  select * into v_event from public.events e where e.id = p_event_id;
  if not found then
    raise exception 'Event not found';
  end if;

  v_tag := coalesce(
    nullif(pg_catalog.btrim(coalesce(p_version_tag, '')), ''),
    case
      when p_job_type = 'event_new' then 'v1'
      else pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYYMMDDHH24MISSUS')
    end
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
    p_job_type,
    m.id,
    v_event.id,
    pg_catalog.jsonb_build_object(
      'event_name', v_event.name,
      'event_date', v_event.event_date,
      'event_time', v_event.event_time,
      'venue', v_event.venue,
      'description', coalesce(v_event.description, ''),
      'event_status', v_event.status,
      'is_cancelled', (v_event.status = 'cancelled'),
      'language_code', coalesce(us.language_code, 'en')
    ),
    'pending',
    pg_catalog.now(),
    p_job_type || ':' || v_event.id::text || ':' || m.id::text || ':' || v_tag
  from public.members m
  inner join public.users u
    on u.member_id = m.id
   and u.status = 'active'
  left join public.user_settings us
    on us.user_id = u.id
  where m.status = 'active'
  on conflict (idempotency_key) do nothing;

  get diagnostics v_inserted_count = row_count;
  return v_inserted_count;
end;
$$;

-- 9f. Enqueue next-day automatic absent reminders for members marked Absent
-- Explicit schedule: Next calendar day at 09:00 AM IST (Asia/Kolkata).
-- Cancels pending/failed jobs if attendance was corrected; processing jobs are
-- re-checked atomically inside deliver_scheduled_chat_job.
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

-- 9g. Worker RPC: Atomically claim due jobs + reclaim stale processing locks
create or replace function public.claim_due_scheduled_chat_jobs(
  p_limit integer default 50,
  p_stale_lock_minutes integer default 5
)
returns setof public.scheduled_chat_jobs
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_now timestamptz := pg_catalog.now();
  v_stale_cutoff timestamptz := v_now - pg_catalog.make_interval(mins => greatest(p_stale_lock_minutes, 1));
begin
  return query
  with due as (
    select j.id
    from public.scheduled_chat_jobs j
    where j.retry_count < j.max_retries
      and (
        (j.status in ('pending', 'failed') and j.scheduled_for <= v_now)
        or (j.status = 'processing' and j.locked_at is not null and j.locked_at <= v_stale_cutoff)
      )
    order by j.scheduled_for asc
    limit greatest(least(p_limit, 200), 1)
    for update skip locked
  )
  update public.scheduled_chat_jobs j
  set
    status = 'processing',
    locked_at = v_now,
    updated_at = v_now
  from due
  where j.id = due.id
  returning j.*;
end;
$$;

-- 9h. Worker RPC: Atomically deliver a claimed job (message + conversation lock/update + job status)
create or replace function public.deliver_scheduled_chat_job(
  p_job_id uuid,
  p_message_text text,
  p_sender_name text default 'Nand Kishor Mandal',
  p_expected_locked_at timestamptz default null
)
returns text
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_job public.scheduled_chat_jobs;
  v_conv public.chat_conversations;
  v_msg_id uuid;
  v_clean_text text;
  v_now timestamptz := pg_catalog.now();
  v_still_absent boolean;
begin
  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    raise exception 'Message text cannot be empty';
  end if;

  select *
  into v_job
  from public.scheduled_chat_jobs j
  where j.id = p_job_id
  for update;

  if not found then
    return 'not_found';
  end if;

  if v_job.status <> 'processing' then
    return 'not_processing';
  end if;

  if p_expected_locked_at is not null and v_job.locked_at is distinct from p_expected_locked_at then
    return 'stale_lock';
  end if;

  -- Guard against attendance correction race for processing absent reminders
  if v_job.job_type = 'absent_reminder' and v_job.event_id is not null then
    select exists (
      select 1
      from public.attendance a
      inner join public.members m on m.id = a.member_id
      where a.event_id = v_job.event_id
        and a.member_id = v_job.member_id
        and a.status = 'absent'
        and m.status = 'active'
    ) into v_still_absent;

    if not coalesce(v_still_absent, false) then
      update public.scheduled_chat_jobs
      set
        status = 'cancelled',
        locked_at = null,
        updated_at = v_now
      where id = v_job.id;

      return 'cancelled';
    end if;
  end if;

  -- Ensure conversation exists and lock it to serialize unread_count increments
  insert into public.chat_conversations (member_id)
  values (v_job.member_id)
  on conflict (member_id) do nothing;

  select *
  into v_conv
  from public.chat_conversations c
  where c.member_id = v_job.member_id
  for update;

  insert into public.chat_messages (
    conversation_id,
    sender_user_id,
    sender_role,
    sender_name,
    message_text,
    message_type,
    event_id,
    idempotency_key
  )
  values (
    v_conv.id,
    null,
    'system',
    coalesce(nullif(pg_catalog.btrim(p_sender_name), ''), 'Nand Kishor Mandal'),
    v_clean_text,
    v_job.job_type,
    v_job.event_id,
    'job:' || v_job.idempotency_key
  )
  on conflict (idempotency_key) do nothing
  returning id into v_msg_id;

  if v_msg_id is not null then
    update public.chat_conversations
    set
      last_message_at = v_now,
      last_message_preview = pg_catalog.left(v_clean_text, 120),
      last_sender_role = 'system',
      member_unread_count = member_unread_count + 1,
      updated_at = v_now
    where id = v_conv.id;
  end if;

  update public.scheduled_chat_jobs
  set
    status = 'sent',
    sent_at = v_now,
    locked_at = null,
    last_error = null,
    updated_at = v_now
  where id = v_job.id;

  return case
    when v_msg_id is not null then 'sent'
    else 'duplicate_skipped'
  end;
end;
$$;

-- 9i. Worker RPC: Record job failure with exponential backoff or terminal dead_letter
create or replace function public.fail_scheduled_chat_job(
  p_job_id uuid,
  p_error text,
  p_expected_locked_at timestamptz default null
)
returns text
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_job public.scheduled_chat_jobs;
  v_next_retry integer;
  v_new_status text;
  v_now timestamptz := pg_catalog.now();
  v_backoff_minutes integer;
begin
  select *
  into v_job
  from public.scheduled_chat_jobs j
  where j.id = p_job_id
  for update;

  if not found then
    return 'not_found';
  end if;

  if v_job.status <> 'processing' then
    return 'not_processing';
  end if;

  if p_expected_locked_at is not null and v_job.locked_at is distinct from p_expected_locked_at then
    return 'stale_lock';
  end if;

  v_next_retry := v_job.retry_count + 1;

  if v_next_retry >= v_job.max_retries then
    v_new_status := 'dead_letter';
    update public.scheduled_chat_jobs
    set
      status = 'dead_letter',
      retry_count = v_next_retry,
      locked_at = null,
      last_error = pg_catalog.left(coalesce(p_error, 'Unknown error'), 500),
      updated_at = v_now
    where id = v_job.id;
  else
    v_new_status := 'failed';
    -- Exponential backoff: 2 min, 4 min, 8 min...
    v_backoff_minutes := pg_catalog.power(2, v_next_retry)::integer;
    update public.scheduled_chat_jobs
    set
      status = 'failed',
      retry_count = v_next_retry,
      scheduled_for = v_now + pg_catalog.make_interval(mins => v_backoff_minutes),
      locked_at = null,
      last_error = pg_catalog.left(coalesce(p_error, 'Unknown error'), 500),
      updated_at = v_now
    where id = v_job.id;
  end if;

  return v_new_status;
end;
$$;

-- 9j. Atomic Event & Attendance RPC Integrations (preserving schema.sql behavior)
create or replace function public.create_event_record(
  p_name text, p_date text, p_time text, p_venue text, p_description text
) returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_id uuid;
begin
  if not public.has_coadmin_perm('can_create_event') then
    raise exception 'Permission denied';
  end if;
  insert into public.events (name, event_date, event_time, venue, description, created_by)
  values (p_name, p_date, p_time, p_venue, p_description, auth.uid())
  returning id into v_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, new_value)
  values (
    auth.uid()::text,
    public.current_user_role(),
    'event_created',
    'events',
    v_id::text,
    pg_catalog.jsonb_build_object('name', p_name, 'date', p_date, 'venue', p_venue)
  );

  -- Automatically broadcast an app notification to all members & admins
  insert into public.app_notifications (title, body, event_id, created_by)
  values (
    'New Event: ' || p_name,
    p_date || ' • ' || p_time || ' at ' || p_venue,
    v_id,
    auth.uid()
  );

  -- Atomically enqueue private in-app chat notifications in the same transaction
  perform public.enqueue_event_chat_notifications(v_id, 'event_new', 'v1');

  return v_id;
end;
$$;

create or replace function public.update_event_record(
  p_event_id uuid, p_name text, p_date text, p_time text, p_venue text, p_description text, p_status text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_perm text := case when p_status = 'cancelled' then 'can_cancel_event' else 'can_edit_event' end;
  v_old jsonb;
begin
  if not public.has_coadmin_perm(v_perm) then
    raise exception 'Permission denied';
  end if;
  select pg_catalog.to_jsonb(e) into v_old from public.events e where e.id = p_event_id;
  update public.events
  set name = p_name, event_date = p_date, event_time = p_time, venue = p_venue,
      description = p_description, status = p_status, updated_at = pg_catalog.now()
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

  -- Atomically enqueue private in-app chat update or cancellation notifications
  perform public.enqueue_event_chat_notifications(
    p_event_id,
    case when p_status = 'cancelled' then 'event_cancelled' else 'event_update' end,
    null
  );
end;
$$;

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
begin
  if not public.has_coadmin_perm('can_take_attendance') then
    raise exception 'Permission denied';
  end if;
  select e.attendance_status into v_att_status from public.events e where e.id = p_event_id;
  if v_att_status = 'completed' then
    raise exception 'Completed attendance can only be edited by Main Admin';
  end if;

  for v_entry in select * from pg_catalog.jsonb_array_elements(p_entries) loop
    v_status := v_entry->>'status';
    v_type := case when v_status = 'present' then coalesce(v_entry->>'attendanceType', 'offline') else null end;
    insert into public.attendance (event_id, event_name, event_date, member_id, member_number, member_name, status, attendance_type, marked_by)
    values (
      p_event_id, p_event_name, p_event_date,
      (v_entry->>'memberId')::uuid, (v_entry->>'memberNumber')::integer, v_entry->>'memberName',
      v_status, v_type, auth.uid()
    )
    on conflict (event_id, member_id) do update set
      status = excluded.status,
      attendance_type = excluded.attendance_type,
      marked_by = auth.uid(),
      marked_at = pg_catalog.now();
  end loop;

  update public.events
  set attendance_status = case when p_mark_completed then 'completed' else 'in_progress' end,
      status = case when p_mark_completed then 'completed' else status end,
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

-- 10. Harden Function Execution Privileges
revoke all on function public.get_or_create_member_conversation(uuid) from public, anon;
revoke all on function public.send_private_chat_message(uuid, text, text) from public, anon;
revoke all on function public.mark_conversation_read(uuid) from public, anon;
revoke all on function public.send_chat_broadcast(text, uuid[], text, text) from public, anon;
revoke all on function public.enqueue_event_chat_notifications(uuid, text, text) from public, anon;
revoke all on function public.enqueue_absent_chat_reminders(uuid) from public, anon;
revoke all on function public.create_event_record(text, text, text, text, text) from public, anon;
revoke all on function public.update_event_record(uuid, text, text, text, text, text, text) from public, anon;
revoke all on function public.save_event_attendance(uuid, text, text, boolean, jsonb) from public, anon;

grant execute on function public.get_or_create_member_conversation(uuid) to authenticated;
grant execute on function public.send_private_chat_message(uuid, text, text) to authenticated;
grant execute on function public.mark_conversation_read(uuid) to authenticated;
grant execute on function public.send_chat_broadcast(text, uuid[], text, text) to authenticated;
grant execute on function public.enqueue_event_chat_notifications(uuid, text, text) to authenticated;
grant execute on function public.enqueue_absent_chat_reminders(uuid) to authenticated;
grant execute on function public.create_event_record(text, text, text, text, text) to authenticated;
grant execute on function public.update_event_record(uuid, text, text, text, text, text, text) to authenticated;
grant execute on function public.save_event_attendance(uuid, text, text, boolean, jsonb) to authenticated;

-- Worker RPCs: strictly service_role only (never authenticated/anon/public)
revoke all on function public.claim_due_scheduled_chat_jobs(integer, integer) from public, anon, authenticated;
revoke all on function public.deliver_scheduled_chat_job(uuid, text, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_scheduled_chat_job(uuid, text, timestamptz) from public, anon, authenticated;

grant execute on function public.claim_due_scheduled_chat_jobs(integer, integer) to service_role;
grant execute on function public.deliver_scheduled_chat_job(uuid, text, text, timestamptz) to service_role;
grant execute on function public.fail_scheduled_chat_job(uuid, text, timestamptz) to service_role;

-- 11. Enable Supabase Realtime for chat tables
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'chat_conversations'
    ) then
      alter publication supabase_realtime add table public.chat_conversations;
    end if;

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'chat_messages'
    ) then
      alter publication supabase_realtime add table public.chat_messages;
    end if;
  end if;
end;
$$;
