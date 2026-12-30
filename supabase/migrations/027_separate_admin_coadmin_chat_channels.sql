-- 027_separate_admin_coadmin_chat_channels.sql
-- Separates Member <-> Main Admin private chats from Member <-> Co-Admin chats:
--   • channel = 'main_admin': Private between Member (or Co-Admin) and Main Admin.
--     Co-Admins NEVER see any Member's 'main_admin' conversation.
--   • channel = 'co_admin': Separate Member <-> Co-Admin chat channel so Members
--     can message Co-Admins separately without mixing with Main Admin messages.

-- 1. Add `channel` column and replace unique(member_id) with unique(member_id, channel)
alter table public.chat_conversations
  add column if not exists channel text not null default 'main_admin'
  check (channel in ('main_admin', 'co_admin'));

do $$
declare
  v_conname text;
begin
  select c.conname
  into v_conname
  from pg_constraint c
  join pg_class t on t.oid = c.conrelid
  join pg_namespace n on n.oid = t.relnamespace
  where n.nspname = 'public'
    and t.relname = 'chat_conversations'
    and c.contype = 'u'
    and pg_get_constraintdef(c.oid) = 'UNIQUE (member_id)';

  if v_conname is not null then
    execute format('alter table public.chat_conversations drop constraint %I', v_conname);
  end if;
end $$;

do $$
begin
  if not exists (
    select 1
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'chat_conversations'
      and c.contype = 'u'
      and pg_get_constraintdef(c.oid) = 'UNIQUE (member_id, channel)'
  ) then
    alter table public.chat_conversations
      add constraint chat_conversations_member_channel_key unique (member_id, channel);
  end if;
end $$;

create index if not exists idx_chat_conversations_channel_last_msg
  on public.chat_conversations (channel, last_message_at desc nulls last);

-- 2. Strict RLS: Co-Admins only see their OWN 'main_admin' thread + Members' 'co_admin' threads
drop policy if exists chat_conversations_select on public.chat_conversations;
create policy chat_conversations_select on public.chat_conversations
for select
to authenticated
using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      (channel = 'main_admin' and member_id = public.current_user_member_id())
      or (
        channel = 'co_admin'
        and (
          public.has_coadmin_perm('can_view_member_chats')
          or public.has_coadmin_perm('can_reply_to_member_chats')
        )
      )
    )
  )
  or (
    public.current_user_role() = 'member'
    and member_id = public.current_user_member_id()
  )
);

drop policy if exists chat_messages_select on public.chat_messages;
create policy chat_messages_select on public.chat_messages
for select
to authenticated
using (
  exists (
    select 1
    from public.chat_conversations c
    where c.id = chat_messages.conversation_id
      and (
        public.current_user_role() = 'main_admin'
        or (
          public.current_user_role() = 'co_admin'
          and (
            (c.channel = 'main_admin' and c.member_id = public.current_user_member_id())
            or (
              c.channel = 'co_admin'
              and (
                public.has_coadmin_perm('can_view_member_chats')
                or public.has_coadmin_perm('can_reply_to_member_chats')
              )
            )
          )
        )
        or (
          public.current_user_role() = 'member'
          and c.member_id = public.current_user_member_id()
        )
      )
  )
);

-- 3. Replace get_or_create_member_conversation with channel support (drop old 1-arg signature)
drop function if exists public.get_or_create_member_conversation(uuid);

create or replace function public.get_or_create_member_conversation(
  p_member_id uuid default null,
  p_channel text default 'main_admin'
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
  v_caller_member_id uuid := public.current_user_member_id();
  v_target_member_id uuid;
  v_target_channel text := coalesce(nullif(pg_catalog.btrim(p_channel), ''), 'main_admin');
  v_conv_id uuid;
begin
  if v_target_channel not in ('main_admin', 'co_admin') then
    raise exception 'Invalid chat channel';
  end if;

  if v_role = 'member' then
    v_target_member_id := v_caller_member_id;
    if v_target_member_id is null then
      raise exception 'Member profile is not linked to this account';
    end if;
    if p_member_id is not null and p_member_id <> v_target_member_id then
      raise exception 'Forbidden: members can only access their own conversation';
    end if;
  elsif v_role = 'main_admin' then
    v_target_member_id := p_member_id;
  elsif v_role = 'co_admin' then
    if (p_member_id is null or (v_caller_member_id is not null and p_member_id = v_caller_member_id))
       and v_target_channel = 'main_admin' then
      v_target_member_id := v_caller_member_id;
      if v_target_member_id is null then
        raise exception 'Member profile is not linked to this Co-Admin account';
      end if;
    else
      if not (
        public.has_coadmin_perm('can_view_member_chats')
        or public.has_coadmin_perm('can_reply_to_member_chats')
      ) then
        raise exception 'Forbidden: missing chat permission';
      end if;
      v_target_member_id := p_member_id;
      v_target_channel := 'co_admin';
    end if;
  else
    raise exception 'Unauthorized';
  end if;

  if v_target_member_id is null then
    raise exception 'member_id is required';
  end if;

  insert into public.chat_conversations (member_id, channel)
  values (v_target_member_id, v_target_channel)
  on conflict (member_id, channel) do nothing;

  select c.id
  into v_conv_id
  from public.chat_conversations c
  where c.member_id = v_target_member_id
    and c.channel = v_target_channel;

  return v_conv_id;
end;
$$;

revoke all on function public.get_or_create_member_conversation(uuid, text) from public, anon;
grant execute on function public.get_or_create_member_conversation(uuid, text) to authenticated;

-- 4. Prevent Co-Admin from sending into a Member's 'main_admin' private conversation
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
  v_is_coadmin_self_thread boolean := false;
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

  v_caller_member_id := public.current_user_member_id();
  if v_role = 'member' then
    if v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id then
      raise exception 'Forbidden: cannot send message to another member conversation';
    end if;
  elsif v_role = 'co_admin' then
    v_is_coadmin_self_thread := (
      v_caller_member_id is not null
      and v_conv.member_id = v_caller_member_id
      and v_conv.channel = 'main_admin'
    );
    if not v_is_coadmin_self_thread then
      if v_conv.channel <> 'co_admin' then
        raise exception 'Forbidden: Co-Admin cannot access Main Admin private member chats';
      end if;
      if not public.has_coadmin_perm('can_reply_to_member_chats') then
        raise exception 'Forbidden: missing can_reply_to_member_chats permission';
      end if;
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
      when v_role = 'main_admin' or (v_role = 'co_admin' and not v_is_coadmin_self_thread)
        then member_unread_count + 1
      else member_unread_count
    end,
    admin_unread_count = case
      when v_role = 'member' or v_is_coadmin_self_thread
        then admin_unread_count + 1
      else admin_unread_count
    end,
    updated_at = v_inserted.created_at
  where id = p_conversation_id;

  return v_inserted;
end;
$$;

-- 5. Update mark_conversation_read & mark_messages_delivered for channel isolation
create or replace function public.mark_conversation_read(
  p_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_caller_member_id uuid := public.current_user_member_id();
  v_conv public.chat_conversations;
  v_now timestamptz := pg_catalog.now();
  v_is_coadmin_self_thread boolean := false;
begin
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

  v_is_coadmin_self_thread := (
    v_role = 'co_admin'
    and v_caller_member_id is not null
    and v_conv.member_id = v_caller_member_id
    and v_conv.channel = 'main_admin'
  );

  if v_role = 'member' or v_is_coadmin_self_thread then
    if v_role = 'member' and (v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id) then
      raise exception 'Forbidden';
    end if;

    update public.chat_messages
    set
      delivered_at = coalesce(delivered_at, v_now),
      read_at = v_now
    where conversation_id = p_conversation_id
      and (
        (v_role = 'member' and sender_role <> 'member')
        or (v_is_coadmin_self_thread and sender_role in ('main_admin', 'system'))
      )
      and (read_at is null or delivered_at is null);

    update public.chat_conversations
    set
      member_unread_count = 0,
      last_message_delivered_at = case
        when (v_role = 'member' and last_sender_role <> 'member')
          or (v_is_coadmin_self_thread and last_sender_role in ('main_admin', 'system'))
          then coalesce(last_message_delivered_at, v_now)
        else last_message_delivered_at
      end,
      last_message_read_at = case
        when (v_role = 'member' and last_sender_role <> 'member')
          or (v_is_coadmin_self_thread and last_sender_role in ('main_admin', 'system'))
          then coalesce(last_message_read_at, v_now)
        else last_message_read_at
      end,
      updated_at = v_now
    where id = p_conversation_id;
  else
    if v_role = 'co_admin' then
      if v_conv.channel <> 'co_admin' or not (
        public.has_coadmin_perm('can_view_member_chats')
        or public.has_coadmin_perm('can_reply_to_member_chats')
      ) then
        raise exception 'Forbidden';
      end if;
    end if;

    update public.chat_messages
    set
      delivered_at = coalesce(delivered_at, v_now),
      read_at = v_now
    where conversation_id = p_conversation_id
      and (
        sender_role = 'member'
        or (v_role = 'main_admin' and sender_role = 'co_admin' and sender_user_id is distinct from v_uid)
      )
      and (read_at is null or delivered_at is null);

    update public.chat_conversations
    set
      admin_unread_count = 0,
      last_message_delivered_at = case
        when last_sender_role = 'member' or (v_role = 'main_admin' and last_sender_role = 'co_admin')
          then coalesce(last_message_delivered_at, v_now)
        else last_message_delivered_at
      end,
      last_message_read_at = case
        when last_sender_role = 'member' or (v_role = 'main_admin' and last_sender_role = 'co_admin')
          then coalesce(last_message_read_at, v_now)
        else last_message_read_at
      end,
      updated_at = v_now
    where id = p_conversation_id;
  end if;
end;
$$;

create or replace function public.mark_messages_delivered(
  p_conversation_id uuid default null
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_member_id uuid := public.current_user_member_id();
  v_vibhag text := public.current_user_vibhag();
  v_now timestamptz := pg_catalog.now();
  v_count integer := 0;
  v_self_count integer := 0;
begin
  if v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    return 0;
  end if;

  if v_role = 'member' then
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

  if v_role = 'co_admin' and v_member_id is not null then
    update public.chat_messages m
    set delivered_at = v_now
    from public.chat_conversations c
    where m.conversation_id = c.id
      and c.member_id = v_member_id
      and c.channel = 'main_admin'
      and (p_conversation_id is null or c.id = p_conversation_id)
      and m.sender_role in ('main_admin', 'system')
      and m.delivered_at is null;

    get diagnostics v_self_count = row_count;

    update public.chat_conversations
    set last_message_delivered_at = coalesce(last_message_delivered_at, v_now)
    where member_id = v_member_id
      and channel = 'main_admin'
      and (p_conversation_id is null or id = p_conversation_id)
      and last_sender_role in ('main_admin', 'system')
      and last_message_delivered_at is null;
  end if;

  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_view_member_chats')
    or public.has_coadmin_perm('can_reply_to_member_chats')
  ) then
    return v_self_count;
  end if;

  update public.chat_messages m
  set delivered_at = v_now
  from public.chat_conversations c
  join public.members mem on mem.id = c.member_id
  where m.conversation_id = c.id
    and (p_conversation_id is null or c.id = p_conversation_id)
    and (
      v_role = 'main_admin'
      or (c.channel = 'co_admin' and mem.vibhag = v_vibhag)
    )
    and (
      m.sender_role = 'member'
      or (v_role = 'main_admin' and m.sender_role = 'co_admin' and m.sender_user_id is distinct from v_uid)
    )
    and m.delivered_at is null;

  get diagnostics v_count = row_count;

  update public.chat_conversations c
  set last_message_delivered_at = coalesce(c.last_message_delivered_at, v_now)
  from public.members mem
  where mem.id = c.member_id
    and (p_conversation_id is null or c.id = p_conversation_id)
    and (
      v_role = 'main_admin'
      or (c.channel = 'co_admin' and mem.vibhag = v_vibhag)
    )
    and (c.last_sender_role = 'member' or (v_role = 'main_admin' and c.last_sender_role = 'co_admin'))
    and c.last_message_delivered_at is null;

  return v_count + v_self_count;
end;
$$;

-- 6. Update existing RPCs that insert into chat_conversations to specify channel = 'main_admin'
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
    insert into public.chat_conversations (member_id, channel)
    values (v_member.id, 'main_admin')
    on conflict (member_id, channel) do nothing;

    select c.id
    into v_conv_id
    from public.chat_conversations c
    where c.member_id = v_member.id
      and c.channel = 'main_admin'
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

  insert into public.chat_conversations (member_id, channel)
  values (v_job.member_id, 'main_admin')
  on conflict (member_id, channel) do nothing;

  select *
  into v_conv
  from public.chat_conversations c
  where c.member_id = v_job.member_id
    and c.channel = 'main_admin'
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

create or replace function public.claim_today_member_birthdays()
returns table (
  member_id uuid,
  user_id uuid,
  full_name text,
  vibhag text,
  language_code text,
  birthday_date date
)
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_ist_now timestamp;
  v_today date;
  v_target_month integer;
  v_target_day integer;
  v_rec record;
  v_dob_clean text;
  v_dob_month integer;
  v_dob_day integer;
  v_parts text[];
  v_p0 integer;
  v_p1 integer;
  v_inserted_id uuid;
  v_conv_id uuid;
  v_wish_text text;
begin
  v_ist_now := now() at time zone 'Asia/Kolkata';
  if extract(hour from v_ist_now) < 7 then
    return;
  end if;

  v_today := v_ist_now::date;
  v_target_month := extract(month from v_today)::integer;
  v_target_day := extract(day from v_today)::integer;

  for v_rec in
    select
      m.id,
      m.full_name,
      coalesce(m.vibhag, 'A') as vibhag,
      m.date_of_birth,
      u.id as uid,
      coalesce(us.language_code, 'gu') as lang
    from public.members m
    left join public.users u on u.member_id = m.id and u.status = 'active'
    left join public.user_settings us on us.user_id = u.id
    where m.status = 'active'
      and nullif(btrim(coalesce(m.date_of_birth, '')), '') is not null
  loop
    v_dob_clean := btrim(v_rec.date_of_birth);
    v_dob_month := null;
    v_dob_day := null;

    if v_dob_clean ~ '^\d{4}[-/]\d{1,2}[-/]\d{1,2}$' then
      v_parts := regexp_split_to_array(v_dob_clean, '[-/]');
      v_dob_month := v_parts[2]::integer;
      v_dob_day := v_parts[3]::integer;
    elsif v_dob_clean ~ '^\d{1,2}[-/]\d{1,2}[-/]\d{2,4}$' then
      v_parts := regexp_split_to_array(v_dob_clean, '[-/]');
      v_p0 := v_parts[1]::integer;
      v_p1 := v_parts[2]::integer;
      if v_p0 >= 1 and v_p0 <= 31 and v_p1 >= 1 and v_p1 <= 12 then
        v_dob_day := v_p0;
        v_dob_month := v_p1;
      elsif v_p0 >= 1 and v_p0 <= 12 and v_p1 >= 1 and v_p1 <= 31 then
        v_dob_month := v_p0;
        v_dob_day := v_p1;
      end if;
    end if;

    if v_dob_month = v_target_month and v_dob_day = v_target_day then
      insert into public.member_birthday_wishes_sent (member_id, birthday_date)
      values (v_rec.id, v_today)
      on conflict (member_id, birthday_date) do nothing
      returning member_birthday_wishes_sent.member_id into v_inserted_id;

      if v_inserted_id is not null then
        if v_rec.lang = 'en' then
          v_wish_text := '🎂 Jay Swaminarayan ' || v_rec.full_name || E' 🙏\nWarmest Birthday Wishes from Nand Kishor Mandal Loyadham! May Bhagwan Swaminarayan bless you with health, devotion, and happiness.';
        else
          v_wish_text := '🎂 જય સ્વામિનારાયણ ' || v_rec.full_name || E' 🙏\nનંદ કિશોર મંડળ લોયાધામ તરફથી તમને જન્મદિવસની ખૂબ ખૂબ હાર્દિક શુભેચ્છા! ભગવાન સ્વામિનારાયણ તમને સુખ, શાંતિ અને સત્સંગનું બળ અર્પે.';
        end if;

        insert into public.chat_conversations (member_id, channel)
        values (v_rec.id, 'main_admin')
        on conflict (member_id, channel) do nothing;

        select c.id into v_conv_id
        from public.chat_conversations c
        where c.member_id = v_rec.id
          and c.channel = 'main_admin'
        for update;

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
          v_conv_id,
          null,
          'system',
          'Nand Kishor Mandal',
          v_wish_text,
          'birthday_wish',
          'bday_wish:' || v_rec.id::text || ':' || v_today::text
        )
        on conflict (idempotency_key) do nothing;

        update public.chat_conversations
        set
          last_message_at = pg_catalog.now(),
          last_message_preview = pg_catalog.left(v_wish_text, 120),
          last_sender_role = 'system',
          member_unread_count = member_unread_count + 1,
          updated_at = pg_catalog.now()
        where id = v_conv_id;

        if v_rec.uid is not null then
          member_id := v_rec.id;
          user_id := v_rec.uid;
          full_name := v_rec.full_name;
          vibhag := v_rec.vibhag;
          language_code := v_rec.lang;
          birthday_date := v_today;
          return next;
        end if;
      end if;
    end if;
  end loop;
end;
$$;

create or replace function public.assign_seva_duty(
  p_title text,
  p_category text,
  p_date text,
  p_time text default '',
  p_vibhag text default 'A',
  p_member_id uuid default null,
  p_notes text default '',
  p_event_id uuid default null,
  p_notify_member boolean default true
) returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_vibhag text := upper(trim(coalesce(p_vibhag, 'A')));
  v_member_name text := '';
  v_duty_id uuid;
  v_conv_id uuid;
  v_msg text;
begin
  if v_uid is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;
  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_create_event')
    or public.has_coadmin_perm('can_edit_event')
  ) then
    raise exception 'Forbidden';
  end if;

  if v_role = 'co_admin' then
    v_vibhag := public.current_user_vibhag();
  elsif v_vibhag not in ('A', 'B') then
    v_vibhag := 'A';
  end if;

  if p_member_id is not null then
    select full_name into v_member_name from public.members where id = p_member_id;
  end if;

  insert into public.seva_duties (
    event_id, title, seva_category, duty_date, duty_time, vibhag,
    assigned_member_id, assigned_member_name, notes, created_by
  ) values (
    p_event_id,
    btrim(p_title),
    coalesce(nullif(btrim(p_category), ''), 'સભા વ્યવસ્થા'),
    btrim(p_date),
    btrim(coalesce(p_time, '')),
    v_vibhag,
    p_member_id,
    coalesce(v_member_name, ''),
    btrim(coalesce(p_notes, '')),
    v_uid
  ) returning id into v_duty_id;

  if coalesce(p_notify_member, true) and p_member_id is not null then
    v_msg := '🙏 જય સ્વામિનારાયણ ' || coalesce(v_member_name, '') || E'\n' ||
      'તમને નવી મંડળ સેવા સોંપવામાં આવી છે:' || E'\n' ||
      '• સેવા: ' || btrim(p_title) || ' (' || coalesce(nullif(btrim(p_category), ''), 'સેવા') || ')' || E'\n' ||
      '• તારીખ: ' || btrim(p_date) ||
      case when length(btrim(coalesce(p_time, ''))) > 0 then ' • ' || btrim(p_time) else '' end ||
      case when length(btrim(coalesce(p_notes, ''))) > 0 then E'\n• વિગત: ' || btrim(p_notes) else '' end;

    insert into public.chat_conversations (member_id, channel)
    values (p_member_id, 'main_admin')
    on conflict (member_id, channel) do nothing;

    select id into v_conv_id
    from public.chat_conversations
    where member_id = p_member_id
      and channel = 'main_admin'
    for update;

    insert into public.chat_messages (
      conversation_id, sender_user_id, sender_role, sender_name,
      message_text, message_type, event_id, idempotency_key
    ) values (
      v_conv_id, v_uid, v_role, 'Nand Kishor Mandal',
      v_msg, 'text', p_event_id, 'seva:' || v_duty_id::text
    );

    update public.chat_conversations
    set
      last_message_at = pg_catalog.now(),
      last_message_preview = pg_catalog.left(v_msg, 120),
      last_sender_role = v_role,
      last_message_delivered_at = null,
      last_message_read_at = null,
      member_unread_count = member_unread_count + 1,
      updated_at = pg_catalog.now()
    where id = v_conv_id;
  end if;

  return v_duty_id;
end;
$$;
