-- ============================================================================
-- Migration 016: WhatsApp-Style Two-Way Chat Deletion
--                ("Delete for Me" & "Delete for Everyone" + Clear Chat)
-- NAND KISHOR MANDAL LOYADHAM
-- ============================================================================

-- 1. Add soft/two-way deletion columns on chat_messages
alter table public.chat_messages
  add column if not exists deleted_for_everyone boolean not null default false,
  add column if not exists deleted_for_everyone_at timestamptz,
  add column if not exists deleted_by_user_id uuid references public.users(id) on delete set null,
  add column if not exists hidden_for_member boolean not null default false,
  add column if not exists hidden_for_admin boolean not null default false;

-- 2. RPC: Delete a single chat message ('me' | 'everyone')
create or replace function public.delete_chat_message(
  p_message_id uuid,
  p_mode text default 'me'
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_caller_member_id uuid;
  v_msg public.chat_messages;
  v_conv public.chat_conversations;
  v_mode text := lower(btrim(coalesce(p_mode, 'me')));
  v_latest_id uuid;
begin
  if v_uid is null or v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    raise exception 'Unauthorized';
  end if;

  if v_mode not in ('me', 'everyone') then
    raise exception 'Invalid delete mode';
  end if;

  select * into v_msg
  from public.chat_messages m
  where m.id = p_message_id
  for update;

  if not found then
    raise exception 'Message not found';
  end if;

  select * into v_conv
  from public.chat_conversations c
  where c.id = v_msg.conversation_id
  for update;

  if not found then
    raise exception 'Conversation not found';
  end if;

  -- Authorization check
  if v_role = 'member' then
    v_caller_member_id := public.current_user_member_id();
    if v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id then
      raise exception 'Forbidden';
    end if;
    if v_mode = 'everyone' and v_msg.sender_role <> 'member' then
      raise exception 'Members can only delete their own messages for everyone';
    end if;
  elsif v_role = 'co_admin' then
    if not (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    ) then
      raise exception 'Forbidden';
    end if;
    if v_mode = 'everyone' and v_msg.sender_user_id is distinct from v_uid then
      raise exception 'Co-Admins can only delete their own sent messages for everyone';
    end if;
  end if;

  if v_mode = 'me' then
    if v_role = 'member' then
      update public.chat_messages
      set hidden_for_member = true
      where id = p_message_id;

      if v_msg.read_at is null and v_msg.sender_role <> 'member' then
        update public.chat_messages
        set read_at = pg_catalog.now()
        where id = p_message_id;

        update public.chat_conversations
        set member_unread_count = greatest(member_unread_count - 1, 0),
            updated_at = pg_catalog.now()
        where id = v_conv.id;
      end if;
    else
      update public.chat_messages
      set hidden_for_admin = true
      where id = p_message_id;

      if v_msg.read_at is null and v_msg.sender_role = 'member' then
        update public.chat_messages
        set read_at = pg_catalog.now()
        where id = p_message_id;

        update public.chat_conversations
        set admin_unread_count = greatest(admin_unread_count - 1, 0),
            updated_at = pg_catalog.now()
        where id = v_conv.id;
      end if;
    end if;
  else
    -- Delete for everyone: wipe text/attachment and show WhatsApp tombstone
    update public.chat_messages
    set
      deleted_for_everyone = true,
      deleted_for_everyone_at = pg_catalog.now(),
      deleted_by_user_id = v_uid,
      message_text = '🚫 This message was deleted',
      attachment_url = null,
      attachment_type = null,
      attachment_name = null,
      read_at = coalesce(read_at, pg_catalog.now())
    where id = p_message_id;

    -- Keep conversation unread counts consistent
    if v_msg.read_at is null then
      if v_msg.sender_role = 'member' then
        update public.chat_conversations
        set admin_unread_count = greatest(admin_unread_count - 1, 0),
            updated_at = pg_catalog.now()
        where id = v_conv.id;
      else
        update public.chat_conversations
        set member_unread_count = greatest(member_unread_count - 1, 0),
            updated_at = pg_catalog.now()
        where id = v_conv.id;
      end if;
    end if;

    -- Update preview if this was the latest message
    select m.id into v_latest_id
    from public.chat_messages m
    where m.conversation_id = v_conv.id
    order by m.created_at desc
    limit 1;

    if v_latest_id = p_message_id then
      update public.chat_conversations
      set last_message_preview = '🚫 This message was deleted',
          updated_at = pg_catalog.now()
      where id = v_conv.id;
    end if;
  end if;
end;
$$;

-- 3. RPC: Clear an entire chat conversation ('me' | 'everyone')
create or replace function public.clear_chat_conversation(
  p_conversation_id uuid,
  p_mode text default 'me'
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_caller_member_id uuid;
  v_conv public.chat_conversations;
  v_mode text := lower(btrim(coalesce(p_mode, 'me')));
begin
  if v_uid is null or v_role is null or v_role not in ('main_admin', 'co_admin', 'member') then
    raise exception 'Unauthorized';
  end if;

  if v_mode not in ('me', 'everyone') then
    raise exception 'Invalid clear mode';
  end if;

  select * into v_conv
  from public.chat_conversations c
  where c.id = p_conversation_id
  for update;

  if not found then
    raise exception 'Conversation not found';
  end if;

  if v_role = 'member' then
    v_caller_member_id := public.current_user_member_id();
    if v_caller_member_id is null or v_conv.member_id is distinct from v_caller_member_id then
      raise exception 'Forbidden';
    end if;
    if v_mode = 'everyone' then
      raise exception 'Only Main Admin can clear a conversation for everyone';
    end if;
  elsif v_role = 'co_admin' then
    if not (
      public.has_coadmin_perm('can_view_member_chats')
      or public.has_coadmin_perm('can_reply_to_member_chats')
    ) then
      raise exception 'Forbidden';
    end if;
    if v_mode = 'everyone' then
      raise exception 'Only Main Admin can clear a conversation for everyone';
    end if;
  end if;

  if v_mode = 'me' then
    if v_role = 'member' then
      update public.chat_messages
      set hidden_for_member = true,
          read_at = coalesce(read_at, pg_catalog.now())
      where conversation_id = p_conversation_id
        and hidden_for_member = false;

      update public.chat_conversations
      set member_unread_count = 0,
          updated_at = pg_catalog.now()
      where id = p_conversation_id;
    else
      update public.chat_messages
      set hidden_for_admin = true,
          read_at = coalesce(read_at, pg_catalog.now())
      where conversation_id = p_conversation_id
        and hidden_for_admin = false;

      update public.chat_conversations
      set admin_unread_count = 0,
          updated_at = pg_catalog.now()
      where id = p_conversation_id;
    end if;
  else
    -- Main Admin clear for everyone
    update public.chat_messages
    set
      deleted_for_everyone = true,
      deleted_for_everyone_at = pg_catalog.now(),
      deleted_by_user_id = v_uid,
      message_text = '🚫 This message was deleted',
      attachment_url = null,
      attachment_type = null,
      attachment_name = null,
      hidden_for_member = true,
      hidden_for_admin = true,
      read_at = coalesce(read_at, pg_catalog.now())
    where conversation_id = p_conversation_id;

    update public.chat_conversations
    set
      member_unread_count = 0,
      admin_unread_count = 0,
      last_message_preview = null,
      last_message_at = null,
      updated_at = pg_catalog.now()
    where id = p_conversation_id;
  end if;
end;
$$;

revoke all on function public.delete_chat_message(uuid, text) from public, anon;
grant execute on function public.delete_chat_message(uuid, text) to authenticated;

revoke all on function public.clear_chat_conversation(uuid, text) from public, anon;
grant execute on function public.clear_chat_conversation(uuid, text) to authenticated;
