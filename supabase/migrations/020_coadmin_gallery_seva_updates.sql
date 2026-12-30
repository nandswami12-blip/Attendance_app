-- ============================================================================
-- Migration 020: Co-Admin Gallery Upload RLS, Seva Duty Roster, & App Updates
-- NAND KISHOR MANDAL LOYADHAM
-- ============================================================================

-- 1. Allow authorized Co-Admins (can_create_event / can_edit_event) to insert
--    gallery_photos and upload gallery/* images in member-photos bucket
drop policy if exists "gallery_coadmin_insert" on public.gallery_photos;
create policy "gallery_coadmin_insert" on public.gallery_photos
for insert to authenticated
with check (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_create_event')
      or public.has_coadmin_perm('can_edit_event')
    )
  )
);

do $$
begin
  execute 'drop policy if exists "gallery_admin_coadmin_storage_insert" on storage.objects';
  execute $p$
    create policy "gallery_admin_coadmin_storage_insert" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'member-photos'
      and (name like 'gallery/%' or name like 'event_banners/%')
      and (
        public.current_user_role() = 'main_admin'
        or (
          public.current_user_role() = 'co_admin'
          and (
            public.has_coadmin_perm('can_create_event')
            or public.has_coadmin_perm('can_edit_event')
          )
        )
      )
    )
  $p$;
exception when others then
  raise warning '[020] storage policy skipped: %', sqlerrm;
end $$;

-- 2. Seva Duty Roster Table (વ્યવસ્થા / સેવા વિભાગ)
create table if not exists public.seva_duties (
  id uuid primary key default gen_random_uuid(),
  event_id uuid references public.events(id) on delete set null,
  title text not null,
  seva_category text not null default 'સભા વ્યવસ્થા',
  duty_date text not null,
  duty_time text not null default '',
  vibhag text not null default 'A' check (vibhag in ('A', 'B')),
  assigned_member_id uuid references public.members(id) on delete set null,
  assigned_member_name text not null default '',
  notes text not null default '',
  status text not null default 'assigned' check (status in ('assigned', 'completed')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_seva_duties_vibhag_date
  on public.seva_duties (vibhag, duty_date desc);

alter table public.seva_duties enable row level security;

drop policy if exists "seva_duties_read" on public.seva_duties;
create policy "seva_duties_read" on public.seva_duties
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() in ('co_admin', 'member')
    and vibhag = public.current_user_vibhag()
  )
);

drop policy if exists "seva_duties_admin_write" on public.seva_duties;
create policy "seva_duties_admin_write" on public.seva_duties
for all using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and vibhag = public.current_user_vibhag()
    and (
      public.has_coadmin_perm('can_create_event')
      or public.has_coadmin_perm('can_edit_event')
    )
  )
)
with check (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and vibhag = public.current_user_vibhag()
    and (
      public.has_coadmin_perm('can_create_event')
      or public.has_coadmin_perm('can_edit_event')
    )
  )
);

grant select, insert, update, delete on public.seva_duties to authenticated;
grant all privileges on public.seva_duties to service_role;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'seva_duties'
    ) then
      alter publication supabase_realtime add table public.seva_duties;
    end if;
  end if;
end $$;

-- Assign / update a Seva Duty + optionally notify assigned member in private chat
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

    insert into public.chat_conversations (member_id)
    values (p_member_id)
    on conflict (member_id) do nothing;

    select id into v_conv_id from public.chat_conversations where member_id = p_member_id for update;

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

revoke all on function public.assign_seva_duty(text, text, text, text, text, uuid, text, uuid, boolean) from public, anon;
grant execute on function public.assign_seva_duty(text, text, text, text, text, uuid, text, uuid, boolean) to authenticated;

-- 3. In-App Update Configuration Table
create table if not exists public.app_config (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.app_config enable row level security;

drop policy if exists "app_config_read_all" on public.app_config;
create policy "app_config_read_all" on public.app_config
for select using (true);

drop policy if exists "app_config_admin_write" on public.app_config;
create policy "app_config_admin_write" on public.app_config
for all using (public.current_user_role() = 'main_admin')
with check (public.current_user_role() = 'main_admin');

grant select on public.app_config to anon, authenticated;
grant insert, update, delete on public.app_config to authenticated;
grant all privileges on public.app_config to service_role;

insert into public.app_config (key, value)
values (
  'android_version',
  '{"version": "1.0.0", "build": 1, "apk_url": "", "notes": "", "force_update": false}'::jsonb
)
on conflict (key) do nothing;

create or replace function public.set_app_update_info(
  p_version text,
  p_build integer,
  p_apk_url text default '',
  p_notes text default '',
  p_force boolean default false
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
begin
  if public.current_user_role() <> 'main_admin' then
    raise exception 'Main Admin only';
  end if;

  insert into public.app_config (key, value, updated_at)
  values (
    'android_version',
    pg_catalog.jsonb_build_object(
      'version', btrim(p_version),
      'build', p_build,
      'apk_url', btrim(coalesce(p_apk_url, '')),
      'notes', btrim(coalesce(p_notes, '')),
      'force_update', coalesce(p_force, false)
    ),
    pg_catalog.now()
  )
  on conflict (key) do update set
    value = excluded.value,
    updated_at = pg_catalog.now();
end;
$$;

revoke all on function public.set_app_update_info(text, integer, text, text, boolean) from public, anon;
grant execute on function public.set_app_update_info(text, integer, text, text, boolean) to authenticated;
