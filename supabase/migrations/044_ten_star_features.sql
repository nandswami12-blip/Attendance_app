-- 044_ten_star_features.sql
-- 1. Sabha Poll / RSVP (`event_rsvps`)
-- 2. Annual Top-10 Regular Members Leaderboard RPC (visible to Members & Admins)
-- 3. Voice Note (`audio`) attachment support in `chat_messages`

-- 1. Event RSVP table
create table if not exists public.event_rsvps (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete cascade,
  status text not null check (status in ('yes', 'no')),
  updated_at timestamptz not null default now(),
  unique (event_id, member_id)
);

alter table public.event_rsvps enable row level security;

drop policy if exists event_rsvps_select on public.event_rsvps;
create policy event_rsvps_select on public.event_rsvps
for select
to authenticated
using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() in ('co_admin', 'member')
    and exists (
      select 1 from public.events e
      where e.id = event_rsvps.event_id
        and e.vibhag = public.current_user_vibhag()
    )
  )
);

grant select on public.event_rsvps to anon, authenticated;
grant all privileges on public.event_rsvps to service_role;

create or replace function public.upsert_event_rsvp(
  p_event_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid := public.current_user_member_id();
  v_clean_status text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_status, '')));
begin
  if v_uid is null or v_member_id is null then
    raise exception 'Unauthorized';
  end if;
  if v_clean_status not in ('yes', 'no') then
    raise exception 'Invalid RSVP status';
  end if;

  insert into public.event_rsvps (event_id, member_id, status, updated_at)
  values (p_event_id, v_member_id, v_clean_status, pg_catalog.now())
  on conflict (event_id, member_id)
  do update set
    status = excluded.status,
    updated_at = pg_catalog.now();
end;
$$;

-- 2. Annual Top-10 Regular Members Leaderboard RPC
create or replace function public.get_vibhag_top_attendance_leaderboard(
  p_vibhag text default null,
  p_limit integer default 10
)
returns table (
  member_id uuid,
  member_number integer,
  full_name text,
  photo_url text,
  present_count integer,
  total_events integer,
  percentage double precision
)
language plpgsql
stable
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_role text := public.current_user_role();
  v_vibhag text;
  v_year_start text := to_char(pg_catalog.now() at time zone 'Asia/Kolkata', 'YYYY') || '-01-01';
  v_safe_limit integer := least(greatest(coalesce(p_limit, 10), 1), 25);
begin
  if v_role is null then
    raise exception 'Unauthorized';
  end if;

  if v_role = 'main_admin' and p_vibhag in ('A', 'B') then
    v_vibhag := p_vibhag;
  else
    v_vibhag := public.current_user_vibhag();
  end if;

  return query
  with stats as (
    select
      m.id,
      m.member_number,
      m.full_name,
      coalesce(nullif(btrim(m.photo_url), ''), nullif(btrim(m.chat_photo_url), '')) as photo_url,
      count(a.id) filter (where a.status = 'present')::integer as present_cnt,
      count(a.id)::integer as total_cnt
    from public.members m
    join public.attendance a on a.member_id = m.id
    join public.events e on e.id = a.event_id
    where m.status = 'active'
      and m.vibhag = v_vibhag
      and e.vibhag = v_vibhag
      and e.status <> 'cancelled'
      and a.event_date >= v_year_start
    group by m.id, m.member_number, m.full_name, m.photo_url, m.chat_photo_url
    having count(a.id) > 0
  )
  select
    s.id,
    s.member_number,
    s.full_name,
    s.photo_url,
    s.present_cnt,
    s.total_cnt,
    round((s.present_cnt::numeric / s.total_cnt::numeric) * 100.0, 1)::double precision as pct
  from stats s
  order by pct desc, s.present_cnt desc, s.member_number asc
  limit v_safe_limit;
end;
$$;

-- 3. Allow 'audio' attachment_type on chat_messages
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
      and t.relname = 'chat_messages'
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%attachment_type%'
  loop
    execute format('alter table public.chat_messages drop constraint %I', v_conname);
  end loop;
end $$;

alter table public.chat_messages
  add constraint chat_messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'pdf', 'audio'));

revoke all on function public.upsert_event_rsvp(uuid, text) from public;
grant execute on function public.upsert_event_rsvp(uuid, text) to anon, authenticated, service_role;

revoke all on function public.get_vibhag_top_attendance_leaderboard(text, integer) from public;
grant execute on function public.get_vibhag_top_attendance_leaderboard(text, integer) to anon, authenticated, service_role;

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

  if v_clean_att_type is not null and v_clean_att_type not in ('image', 'pdf', 'audio') then
    raise exception 'Invalid attachment type';
  end if;

  v_clean_text := pg_catalog.btrim(coalesce(p_message_text, ''));
  if pg_catalog.length(v_clean_text) = 0 then
    if v_clean_att_url is null then
      raise exception 'Message text cannot be empty';
    elsif v_clean_att_type = 'pdf' then
      v_clean_text := coalesce(v_clean_att_name, '📄 PDF Document');
    elsif v_clean_att_type = 'audio' then
      v_clean_text := '🎤 Voice Message';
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
    when v_clean_att_type = 'audio' then '🎤 Voice Message'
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

grant execute on function public.send_private_chat_message(uuid, text, text, text, text, text) to anon, authenticated, service_role;
