-- ============================================================================
-- Migration 014: WhatsApp-Style Chat Media, Member Birthday Wishes,
--                & Gallery/Video Upload Announcements
-- NAND KISHOR MANDAL LOYADHAM
-- ============================================================================

-- 1. Chat Messages: support image & PDF attachments + birthday_wish type
alter table public.chat_messages
  add column if not exists attachment_url text,
  add column if not exists attachment_type text,
  add column if not exists attachment_name text;

do $$
declare
  v_con record;
begin
  for v_con in
    select conname
    from pg_constraint
    where conrelid = 'public.chat_messages'::regclass
      and contype = 'c'
      and (
        pg_get_constraintdef(oid) ilike '%message_type%'
        or pg_get_constraintdef(oid) ilike '%attachment_type%'
      )
  loop
    execute format('alter table public.chat_messages drop constraint if exists %I', v_con.conname);
  end loop;
end $$;

alter table public.chat_messages
  add constraint chat_messages_message_type_check check (
    message_type in (
      'text',
      'broadcast',
      'event_new',
      'event_update',
      'event_cancelled',
      'absent_reminder',
      'birthday_wish',
      'system'
    )
  );

alter table public.chat_messages
  add constraint chat_messages_attachment_type_check check (
    attachment_type is null or attachment_type in ('image', 'pdf')
  );

-- 2. Allow all authenticated users to upload & read chat_attachments in member-photos bucket
do $$
begin
  execute 'drop policy if exists "chat_attachments_auth_insert" on storage.objects';
  execute $p$
    create policy "chat_attachments_auth_insert" on storage.objects
    for insert to authenticated
    with check (bucket_id = 'member-photos' and name like 'chat_attachments/%')
  $p$;

  execute 'drop policy if exists "chat_attachments_public_select" on storage.objects';
  execute $p$
    create policy "chat_attachments_public_select" on storage.objects
    for select to public
    using (bucket_id = 'member-photos' and name like 'chat_attachments/%')
  $p$;
exception when others then
  raise warning '[014] storage policy setup skipped: %', sqlerrm;
end $$;

-- 3. Update send_private_chat_message to accept optional attachment fields
drop function if exists public.send_private_chat_message(uuid, text, text);
drop function if exists public.send_private_chat_message(uuid, text, text, text, text, text);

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

revoke all on function public.send_private_chat_message(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.send_private_chat_message(uuid, text, text, text, text, text) to authenticated;

-- 4. Update send_chat_broadcast to accept optional attachment fields
drop function if exists public.send_chat_broadcast(text, uuid[], text, text);
drop function if exists public.send_chat_broadcast(text, uuid[], text, text, text, text, text);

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

revoke all on function public.send_chat_broadcast(text, uuid[], text, text, text, text, text) from public, anon;
grant execute on function public.send_chat_broadcast(text, uuid[], text, text, text, text, text) to authenticated;

-- 5. Member Birthday Auto Wish Log & Claim RPC (at >=07:00 AM IST on member's birthday)
create table if not exists public.member_birthday_wishes_sent (
  member_id uuid not null references public.members(id) on delete cascade,
  birthday_date date not null,
  sent_at timestamptz not null default now(),
  primary key (member_id, birthday_date)
);

alter table public.member_birthday_wishes_sent enable row level security;
revoke all on public.member_birthday_wishes_sent from public, anon, authenticated;
grant all privileges on public.member_birthday_wishes_sent to service_role;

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

        insert into public.chat_conversations (member_id)
        values (v_rec.id)
        on conflict (member_id) do nothing;

        select c.id into v_conv_id
        from public.chat_conversations c
        where c.member_id = v_rec.id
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

revoke all on function public.claim_today_member_birthdays() from public, anon, authenticated;
grant execute on function public.claim_today_member_birthdays() to service_role;

-- 6. Announcement helper RPC for Gallery Photos & Videos
create or replace function public.announce_media_upload(
  p_media_kind text,
  p_title text,
  p_event_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text := public.current_user_role();
  v_notif_id uuid;
  v_notif_title text;
  v_notif_body text;
begin
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;

  if p_media_kind = 'video' then
    v_notif_title := '🎬 નવો સત્સંગ વિડિઓ: ' || coalesce(nullif(btrim(p_title), ''), 'Mandal Video');
    v_notif_body := 'મંડળ વિડિઓ વિભાગમાં નવો વિડિઓ ઉમેરાયો છે.';
  else
    v_notif_title := '📸 નવા ગેલેરી ફોટા: ' || coalesce(nullif(btrim(p_title), ''), 'Mandal Gallery');
    v_notif_body := 'ગેલેરીમાં નવા ફોટા અપલોડ થયા છે. જોવા માટે ટચ કરો.';
  end if;

  insert into public.app_notifications (title, body, event_id, created_by)
  values (v_notif_title, v_notif_body, p_event_id, auth.uid())
  returning id into v_notif_id;

  return v_notif_id;
end;
$$;

revoke all on function public.announce_media_upload(text, text, uuid) from public, anon;
grant execute on function public.announce_media_upload(text, text, uuid) to authenticated;
