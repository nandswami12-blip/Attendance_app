-- ============================================================================
-- Migration 017: WhatsApp-Style Delivery & Read Receipts + Admin Reports
--                (Sent ✓ / Delivered ✓✓ / Seen Blue ✓✓ + Broadcast Reports)
-- NAND KISHOR MANDAL LOYADHAM
-- ============================================================================

-- 1. Add delivered_at to chat_messages & receipt summary to chat_conversations
alter table public.chat_messages
  add column if not exists delivered_at timestamptz;

alter table public.chat_conversations
  add column if not exists last_message_delivered_at timestamptz,
  add column if not exists last_message_read_at timestamptz;

-- Backfill delivered_at where read_at is already set
update public.chat_messages
set delivered_at = read_at
where read_at is not null
  and delivered_at is null;

-- 2. Update send_private_chat_message to reset conversation receipt timestamps
create or replace function public.send_private_chat_message(
  p_conversation_id uuid,
  p_message_text text,
  p_idempotency_key text default null,
  p_attachment_url text default null,
  p_attachment_type text default null,
  p_attachment_name text default null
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
  v_clean_att_url text;
  v_clean_att_type text;
  v_clean_att_name text;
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

  v_clean_att_url := nullif(pg_catalog.btrim(coalesce(p_attachment_url, '')), '');
  v_clean_att_type := nullif(pg_catalog.lower(pg_catalog.btrim(coalesce(p_attachment_type, ''))), '');
  v_clean_att_name := nullif(pg_catalog.btrim(coalesce(p_attachment_name, '')), '');

  if v_clean_att_type is not null and v_clean_att_type not in ('image', 'pdf') then
    raise exception 'Invalid attachment type';
  end if;

  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    if v_clean_att_url is null then
      raise exception 'Message text cannot be empty';
    elsif v_clean_att_type = 'pdf' then
      v_clean_text := coalesce(v_clean_att_name, '📄 PDF Document');
    else
      v_clean_text := '📷 Photo';
    end if;
  end if;

  select *
  into v_conv
  from public.chat_conversations c
  where c.id = p_conversation_id
  for update;

  if not found then
    raise exception 'Conversation not found';
  end if;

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
    attachment_url,
    attachment_type,
    attachment_name,
    idempotency_key
  )
  values (
    p_conversation_id,
    v_uid,
    v_role,
    coalesce(v_sender_name, v_role),
    v_clean_text,
    'text',
    v_clean_att_url,
    v_clean_att_type,
    v_clean_att_name,
    p_idempotency_key
  )
  returning * into v_inserted;

  v_preview := case
    when v_clean_att_type = 'image' and v_clean_text = '📷 Photo' then '📷 Photo'
    when v_clean_att_type = 'image' then '📷 ' || pg_catalog.left(v_clean_text, 110)
    when v_clean_att_type = 'pdf' then '📄 ' || pg_catalog.left(coalesce(v_clean_att_name, v_clean_text), 110)
    else pg_catalog.left(v_clean_text, 120)
  end;

  update public.chat_conversations
  set
    last_message_at = v_inserted.created_at,
    last_message_preview = v_preview,
    last_sender_role = v_role,
    last_message_delivered_at = null,
    last_message_read_at = null,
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

-- 3. Update send_chat_broadcast to reset conversation receipt timestamps
create or replace function public.send_chat_broadcast(
  p_message_text text,
  p_member_ids uuid[] default null,
  p_title text default null,
  p_idempotency_key text default null,
  p_attachment_url text default null,
  p_attachment_type text default null,
  p_attachment_name text default null
)
returns public.chat_broadcasts
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid;
  v_role text;
  v_sender_name text;
  v_clean_text text;
  v_clean_att_url text;
  v_clean_att_type text;
  v_clean_att_name text;
  v_existing public.chat_broadcasts;
  v_broadcast public.chat_broadcasts;
  v_target_mode text;
  v_member record;
  v_conv_id uuid;
  v_inserted_msg_id uuid;
  v_count integer := 0;
  v_msg_key text;
  v_preview text;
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

  v_clean_att_url := nullif(pg_catalog.btrim(coalesce(p_attachment_url, '')), '');
  v_clean_att_type := nullif(pg_catalog.lower(pg_catalog.btrim(coalesce(p_attachment_type, ''))), '');
  v_clean_att_name := nullif(pg_catalog.btrim(coalesce(p_attachment_name, '')), '');

  if v_clean_att_type is not null and v_clean_att_type not in ('image', 'pdf') then
    raise exception 'Invalid attachment type';
  end if;

  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    if v_clean_att_url is null then
      raise exception 'Broadcast message cannot be empty';
    elsif v_clean_att_type = 'pdf' then
      v_clean_text := coalesce(v_clean_att_name, '📄 PDF Document');
    else
      v_clean_text := '📷 Photo';
    end if;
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

  v_preview := case
    when v_clean_att_type = 'image' and v_clean_text = '📷 Photo' then '📷 Photo'
    when v_clean_att_type = 'image' then '📷 ' || pg_catalog.left(v_clean_text, 110)
    when v_clean_att_type = 'pdf' then '📄 ' || pg_catalog.left(coalesce(v_clean_att_name, v_clean_text), 110)
    else pg_catalog.left(v_clean_text, 120)
  end;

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
      attachment_url,
      attachment_type,
      attachment_name,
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
      v_clean_att_url,
      v_clean_att_type,
      v_clean_att_name,
      v_msg_key
    )
    on conflict (idempotency_key) do nothing
    returning id into v_inserted_msg_id;

    if v_inserted_msg_id is not null then
      update public.chat_conversations
      set
        last_message_at = v_now,
        last_message_preview = v_preview,
        last_sender_role = v_role,
        last_message_delivered_at = null,
        last_message_read_at = null,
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

-- 4. Update deliver_scheduled_chat_job to reset conversation receipt timestamps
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
      last_message_delivered_at = null,
      last_message_read_at = null,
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

-- 5. Update mark_conversation_read to set both delivered_at and read_at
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
  v_now timestamptz := pg_catalog.now();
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
    set
      delivered_at = coalesce(delivered_at, v_now),
      read_at = v_now
    where conversation_id = p_conversation_id
      and sender_role <> 'member'
      and (read_at is null or delivered_at is null);

    update public.chat_conversations
    set
      member_unread_count = 0,
      last_message_delivered_at = case
        when last_sender_role <> 'member' then coalesce(last_message_delivered_at, v_now)
        else last_message_delivered_at
      end,
      last_message_read_at = case
        when last_sender_role <> 'member' then coalesce(last_message_read_at, v_now)
        else last_message_read_at
      end,
      updated_at = v_now
    where id = p_conversation_id;
  else
    if v_role = 'co_admin' and not (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    ) then
      raise exception 'Forbidden';
    end if;

    update public.chat_messages
    set
      delivered_at = coalesce(delivered_at, v_now),
      read_at = v_now
    where conversation_id = p_conversation_id
      and sender_role = 'member'
      and (read_at is null or delivered_at is null);

    update public.chat_conversations
    set
      admin_unread_count = 0,
      last_message_delivered_at = case
        when last_sender_role = 'member' then coalesce(last_message_delivered_at, v_now)
        else last_message_delivered_at
      end,
      last_message_read_at = case
        when last_sender_role = 'member' then coalesce(last_message_read_at, v_now)
        else last_message_read_at
      end,
      updated_at = v_now
    where id = p_conversation_id;
  end if;
end;
$$;

-- 6. New RPC: mark_messages_delivered (called when recipient device syncs)
create or replace function public.mark_messages_delivered(
  p_conversation_id uuid default null
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
  v_member_id uuid;
  v_vibhag text;
  v_now timestamptz := pg_catalog.now();
  v_count integer := 0;
begin
  if v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    return 0;
  end if;

  if v_role = 'member' then
    v_member_id := public.current_user_member_id();
    if v_member_id is null then
      return 0;
    end if;

    update public.chat_messages m
    set delivered_at = v_now
    from public.chat_conversations c
    where m.conversation_id = c.id
      and c.member_id = v_member_id
      and (p_conversation_id is null or c.id = p_conversation_id)
      and m.sender_role <> 'member'
      and m.delivered_at is null;

    get diagnostics v_count = row_count;

    update public.chat_conversations
    set last_message_delivered_at = coalesce(last_message_delivered_at, v_now)
    where member_id = v_member_id
      and (p_conversation_id is null or id = p_conversation_id)
      and last_sender_role <> 'member'
      and last_message_delivered_at is null;

    return v_count;
  end if;

  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
  ) then
    return 0;
  end if;

  v_vibhag := public.current_user_vibhag();

  update public.chat_messages m
  set delivered_at = v_now
  from public.chat_conversations c
  join public.members mem on mem.id = c.member_id
  where m.conversation_id = c.id
    and (p_conversation_id is null or c.id = p_conversation_id)
    and (v_role = 'main_admin' or mem.vibhag = v_vibhag)
    and m.sender_role = 'member'
    and m.delivered_at is null;

  get diagnostics v_count = row_count;

  update public.chat_conversations c
  set last_message_delivered_at = coalesce(c.last_message_delivered_at, v_now)
  from public.members mem
  where mem.id = c.member_id
    and (p_conversation_id is null or c.id = p_conversation_id)
    and (v_role = 'main_admin' or mem.vibhag = v_vibhag)
    and c.last_sender_role = 'member'
    and c.last_message_delivered_at is null;

  return v_count;
end;
$$;

-- 7. Admin RPC: Broadcast & Event Chat Delivery/Read Summary Report
create or replace function public.get_broadcast_delivery_report()
returns table (
  broadcast_id uuid,
  title text,
  message_text text,
  sender_role text,
  target_mode text,
  created_at timestamptz,
  total_count bigint,
  delivered_count bigint,
  not_delivered_count bigint,
  read_count bigint
)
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
    public.has_coadmin_perm('can_send_chat_broadcast')
    or public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
  ) then
    raise exception 'Forbidden';
  end if;

  return query
  select
    b.id as broadcast_id,
    b.title,
    b.message_text,
    b.sender_role,
    b.target_mode,
    b.created_at,
    count(m.id)::bigint as total_count,
    count(m.id) filter (where m.delivered_at is not null or m.read_at is not null)::bigint as delivered_count,
    count(m.id) filter (where m.delivered_at is null and m.read_at is null)::bigint as not_delivered_count,
    count(m.id) filter (where m.read_at is not null)::bigint as read_count
  from public.chat_broadcasts b
  left join public.chat_messages m on m.broadcast_batch_id = b.id
  group by b.id
  order by b.created_at desc
  limit 60;
end;
$$;

-- 8. Admin RPC: Member-by-member breakdown for a Broadcast
create or replace function public.get_broadcast_recipients_status(
  p_broadcast_id uuid
)
returns table (
  member_id uuid,
  conversation_id uuid,
  member_number integer,
  full_name text,
  mobile_number text,
  vibhag text,
  delivered_at timestamptz,
  read_at timestamptz,
  sent_at timestamptz
)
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
    public.has_coadmin_perm('can_send_chat_broadcast')
    or public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
  ) then
    raise exception 'Forbidden';
  end if;

  return query
  select
    mem.id as member_id,
    c.id as conversation_id,
    mem.member_number,
    mem.full_name,
    mem.mobile_number,
    coalesce(mem.vibhag, 'A') as vibhag,
    coalesce(m.delivered_at, m.read_at) as delivered_at,
    m.read_at,
    m.created_at as sent_at
  from public.chat_messages m
  join public.chat_conversations c on c.id = m.conversation_id
  join public.members mem on mem.id = c.member_id
  where m.broadcast_batch_id = p_broadcast_id
    and (v_role = 'main_admin' or coalesce(mem.vibhag, 'A') = public.current_user_vibhag())
  order by mem.member_number asc;
end;
$$;

-- 9. Admin RPC: Event Notification Delivery & Read Summary + Member Breakdown
create or replace function public.get_event_chat_delivery_report()
returns table (
  event_id uuid,
  event_name text,
  event_date text,
  vibhag text,
  last_sent_at timestamptz,
  total_count bigint,
  delivered_count bigint,
  not_delivered_count bigint,
  read_count bigint
)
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
    public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
    or public.has_coadmin_perm('can_create_event')
  ) then
    raise exception 'Forbidden';
  end if;

  return query
  select
    e.id as event_id,
    e.name as event_name,
    e.event_date,
    coalesce(e.vibhag, 'A') as vibhag,
    max(m.created_at) as last_sent_at,
    count(m.id)::bigint as total_count,
    count(m.id) filter (where m.delivered_at is not null or m.read_at is not null)::bigint as delivered_count,
    count(m.id) filter (where m.delivered_at is null and m.read_at is null)::bigint as not_delivered_count,
    count(m.id) filter (where m.read_at is not null)::bigint as read_count
  from public.events e
  join public.chat_messages m on m.event_id = e.id
  where m.message_type in ('event_new', 'event_update', 'event_cancelled')
    and (v_role = 'main_admin' or coalesce(e.vibhag, 'A') = public.current_user_vibhag())
  group by e.id
  order by max(m.created_at) desc
  limit 60;
end;
$$;

create or replace function public.get_event_chat_recipients_status(
  p_event_id uuid
)
returns table (
  member_id uuid,
  conversation_id uuid,
  member_number integer,
  full_name text,
  mobile_number text,
  vibhag text,
  delivered_at timestamptz,
  read_at timestamptz,
  sent_at timestamptz
)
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
    public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
    or public.has_coadmin_perm('can_create_event')
  ) then
    raise exception 'Forbidden';
  end if;

  return query
  select distinct on (mem.id)
    mem.id as member_id,
    c.id as conversation_id,
    mem.member_number,
    mem.full_name,
    mem.mobile_number,
    coalesce(mem.vibhag, 'A') as vibhag,
    coalesce(m.delivered_at, m.read_at) as delivered_at,
    m.read_at,
    m.created_at as sent_at
  from public.chat_messages m
  join public.chat_conversations c on c.id = m.conversation_id
  join public.members mem on mem.id = c.member_id
  where m.event_id = p_event_id
    and m.message_type in ('event_new', 'event_update', 'event_cancelled')
    and (v_role = 'main_admin' or coalesce(mem.vibhag, 'A') = public.current_user_vibhag())
  order by mem.id, m.created_at desc;
end;
$$;

revoke all on function public.mark_messages_delivered(uuid) from public, anon;
grant execute on function public.mark_messages_delivered(uuid) to authenticated;

revoke all on function public.get_broadcast_delivery_report() from public, anon;
grant execute on function public.get_broadcast_delivery_report() to authenticated;

revoke all on function public.get_broadcast_recipients_status(uuid) from public, anon;
grant execute on function public.get_broadcast_recipients_status(uuid) to authenticated;

revoke all on function public.get_event_chat_delivery_report() from public, anon;
grant execute on function public.get_event_chat_delivery_report() to authenticated;

revoke all on function public.get_event_chat_recipients_status(uuid) from public, anon;
grant execute on function public.get_event_chat_recipients_status(uuid) to authenticated;
