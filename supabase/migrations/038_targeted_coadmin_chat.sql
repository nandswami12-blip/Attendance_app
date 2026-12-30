-- 038_targeted_coadmin_chat.sql
-- Allows Members to pick and message a SPECIFIC Co-Admin privately
-- using channel = 'co_admin:<coadmin_user_id>' (keeping unique (member_id, channel)
-- intact so all existing broadcast/seva/birthday RPCs continue working unchanged).

-- 1. Relax channel check constraint to allow 'co_admin:<uuid>'
do $$
declare
  v_conname text;
begin
  for v_conname in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'chat_conversations'
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%channel%'
  loop
    execute format('alter table public.chat_conversations drop constraint %I', v_conname);
  end loop;
end $$;

alter table public.chat_conversations
  add constraint chat_conversations_channel_check
  check (
    channel = 'main_admin'
    or channel = 'co_admin'
    or channel like 'co_admin:%'
  );

-- 2. RPC: List active Co-Admins in caller's Vibhag so Members can choose one
create or replace function public.get_vibhag_coadmins()
returns table (
  id uuid,
  name text,
  mobile_number text,
  vibhag text
)
language sql
stable
security definer
set search_path = pg_catalog, public, pg_temp
as $$
  select
    u.id,
    coalesce(nullif(btrim(u.name), ''), 'Co-Admin') as name,
    coalesce(btrim(u.mobile_number), '') as mobile_number,
    coalesce(u.vibhag, 'A') as vibhag
  from public.users u
  where u.role = 'co_admin'
    and u.status = 'active'
    and (
      public.current_user_role() = 'main_admin'
      or coalesce(u.vibhag, 'A') = public.current_user_vibhag()
    )
  order by u.name asc;
$$;

revoke all on function public.get_vibhag_coadmins() from public, anon;
grant execute on function public.get_vibhag_coadmins() to authenticated;

-- 3. Update RLS so each Co-Admin only sees general 'co_admin' or their own 'co_admin:<uid>'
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
        (channel = 'co_admin' or channel = ('co_admin:' || auth.uid()::text))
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
              (c.channel = 'co_admin' or c.channel = ('co_admin:' || auth.uid()::text))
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

-- 4. Update get_or_create_member_conversation to accept 'co_admin:<uid>'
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
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_caller_member_id uuid := public.current_user_member_id();
  v_target_member_id uuid;
  v_target_channel text := coalesce(nullif(pg_catalog.btrim(p_channel), ''), 'main_admin');
  v_conv_id uuid;
begin
  if not (
    v_target_channel = 'main_admin'
    or v_target_channel = 'co_admin'
    or v_target_channel like 'co_admin:%'
  ) then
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
      if v_target_channel = 'main_admin' then
        v_target_channel := 'co_admin:' || v_uid::text;
      end if;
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

-- 5. Update send_private_chat_message & mark_conversation_read for 'co_admin:<uid>'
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
      if not (v_conv.channel = 'co_admin' or v_conv.channel = ('co_admin:' || v_uid::text)) then
        raise exception 'Forbidden: Co-Admin cannot access this private conversation';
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
      if not (v_conv.channel = 'co_admin' or v_conv.channel = ('co_admin:' || v_uid::text))
         or not (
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
