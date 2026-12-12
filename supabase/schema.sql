-- NAND KISHOR MANDAL LOYADHAM — Supabase PostgreSQL Schema & RLS Policies
-- 100% Free Plan compatible (no credit card required)

create extension if not exists "pgcrypto";

-- Sequence for atomic, non-reusable Member Numbers (1, 2, 3...)
create sequence if not exists public.member_number_seq start 1 increment 1;

-- 1. Users table (linked to Supabase Auth)
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('main_admin', 'co_admin', 'member')),
  member_id uuid,
  name text not null,
  mobile_number text not null,
  email text not null,
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. Co-Admin Permissions
create table if not exists public.roles_permissions (
  user_id uuid primary key references public.users(id) on delete cascade,
  can_add_member boolean not null default true,
  can_edit_member boolean not null default false,
  can_toggle_member_status boolean not null default false,
  can_create_event boolean not null default false,
  can_edit_event boolean not null default false,
  can_cancel_event boolean not null default false,
  can_take_attendance boolean not null default true,
  can_view_reports boolean not null default false,
  can_prepare_reminders boolean not null default false
);

-- 3. User Language Settings
create table if not exists public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  language_code text not null default 'en' check (language_code in ('en', 'gu')),
  updated_at timestamptz not null default now()
);

-- 4. Members
create table if not exists public.members (
  id uuid primary key default gen_random_uuid(),
  uid uuid references auth.users(id),
  member_number integer not null unique default nextval('public.member_number_seq'),
  full_name text not null,
  mobile_number text not null unique,
  email text not null unique,
  photo_url text default '',
  notes text default '',
  address text default '',
  date_of_birth text default '',
  gender text default '',
  join_date text default '',
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 5. WhatsApp Consent
create table if not exists public.whatsapp_consent (
  member_id uuid primary key references public.members(id) on delete cascade,
  has_consented boolean not null default false,
  method text not null default 'in_person' check (method in ('in_person', 'written', 'app', 'withdrawn')),
  consented_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

-- 6. Events
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  event_date text not null,
  event_time text not null default '',
  venue text not null,
  description text not null default '',
  status text not null default 'planned' check (status in ('planned', 'completed', 'cancelled')),
  attendance_status text not null default 'not_started' check (attendance_status in ('not_started', 'in_progress', 'completed')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 7. Attendance (unique constraint prevents duplicate attendance per event + member)
create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  event_name text not null,
  event_date text not null,
  member_id uuid not null references public.members(id) on delete cascade,
  member_number integer not null,
  member_name text not null,
  status text not null check (status in ('present', 'absent', 'leave')),
  attendance_type text check (
    (status = 'present' and attendance_type in ('online', 'offline'))
    or (status <> 'present' and attendance_type is null)
  ),
  marked_by uuid references auth.users(id),
  marked_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  updated_at timestamptz,
  edit_reason text,
  unique (event_id, member_id)
);

-- 8. Reminder Logs
create table if not exists public.reminder_logs (
  id uuid primary key default gen_random_uuid(),
  event_id uuid references public.events(id) on delete cascade,
  template_type text not null,
  target_count integer not null default 0,
  opened_count integer not null default 0,
  status text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

-- 9. Immutable Activity Logs
create table if not exists public.activity_logs (
  id uuid primary key default gen_random_uuid(),
  actor_uid text not null,
  actor_role text not null,
  action text not null,
  target_collection text not null,
  target_id text not null,
  old_value jsonb,
  new_value jsonb,
  reason text,
  timestamp timestamptz not null default now()
);

-- 10. Backup Logs
create table if not exists public.backup_logs (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('backup', 'restore')),
  drive_file_id text,
  file_name text,
  status text not null,
  record_counts jsonb,
  performed_by uuid references auth.users(id),
  timestamp timestamptz not null default now()
);

-- Helper RLS functions
create or replace function public.current_user_role()
returns text language sql stable security definer as $$
  select role from public.users where id = auth.uid() and status = 'active' limit 1;
$$;

create or replace function public.current_user_member_id()
returns uuid language sql stable security definer as $$
  select member_id from public.users where id = auth.uid() and status = 'active' limit 1;
$$;

create or replace function public.has_coadmin_perm(p_col text)
returns boolean language plpgsql stable security definer as $$
declare
  v_role text;
  v_allowed boolean := false;
begin
  select role into v_role from public.users where id = auth.uid() and status = 'active';
  if v_role = 'main_admin' then return true; end if;
  if v_role <> 'co_admin' then return false; end if;
  execute format('select %I from public.roles_permissions where user_id = $1', p_col)
    into v_allowed using auth.uid();
  return coalesce(v_allowed, false);
end;
$$;

-- Enable RLS on all tables
alter table public.users enable row level security;
alter table public.roles_permissions enable row level security;
alter table public.user_settings enable row level security;
alter table public.members enable row level security;
alter table public.whatsapp_consent enable row level security;
alter table public.events enable row level security;
alter table public.attendance enable row level security;
alter table public.reminder_logs enable row level security;
alter table public.activity_logs enable row level security;
alter table public.backup_logs enable row level security;

-- RLS Policies
create policy "users_read_own_or_admin" on public.users for select
  using (auth.uid() = id or public.current_user_role() = 'main_admin');

create policy "perms_read_own_or_admin" on public.roles_permissions for select
  using (auth.uid() = user_id or public.current_user_role() = 'main_admin');

create policy "settings_own_rw" on public.user_settings for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "members_read" on public.members for select
  using (
    public.current_user_role() in ('main_admin', 'co_admin')
    or id = public.current_user_member_id()
  );
create policy "members_update_photo" on public.members for update
  using (public.has_coadmin_perm('can_add_member') or public.has_coadmin_perm('can_edit_member'));

create policy "consent_read" on public.whatsapp_consent for select
  using (
    public.current_user_role() in ('main_admin', 'co_admin')
    or member_id = public.current_user_member_id()
  );
create policy "consent_write" on public.whatsapp_consent for all
  using (
    public.has_coadmin_perm('can_add_member')
    or public.has_coadmin_perm('can_edit_member')
    or member_id = public.current_user_member_id()
  )
  with check (
    public.has_coadmin_perm('can_add_member')
    or public.has_coadmin_perm('can_edit_member')
    or member_id = public.current_user_member_id()
  );

create policy "events_read_active" on public.events for select
  using (public.current_user_role() is not null);

create policy "attendance_read" on public.attendance for select
  using (
    public.current_user_role() in ('main_admin', 'co_admin')
    or member_id = public.current_user_member_id()
  );

create policy "reminder_logs_rw" on public.reminder_logs for all
  using (public.has_coadmin_perm('can_prepare_reminders'))
  with check (public.has_coadmin_perm('can_prepare_reminders'));

create policy "activity_logs_admin_read" on public.activity_logs for select
  using (public.current_user_role() = 'main_admin');

create policy "backup_logs_admin_rw" on public.backup_logs for all
  using (public.current_user_role() = 'main_admin')
  with check (public.current_user_role() = 'main_admin');

-- RPCs (SECURITY DEFINER)
create or replace function public.resolve_login_email(p_mobile text)
returns text language sql security definer as $$
  select email from public.users
  where mobile_number = regexp_replace(p_mobile, '[^0-9]', '', 'g')
    and status = 'active'
  limit 1;
$$;

create or replace function public.log_security_event(
  p_action text,
  p_target_id text,
  p_reason text
) returns void language plpgsql security definer as $$
begin
  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, reason)
  values (coalesce(auth.uid()::text, 'anonymous'), coalesce(public.current_user_role(), 'anonymous'), p_action, 'security', p_target_id, p_reason);
end;
$$;

create or replace function public.create_event_record(
  p_name text, p_date text, p_time text, p_venue text, p_description text
) returns uuid language plpgsql security definer as $$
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
  values (auth.uid()::text, public.current_user_role(), 'event_created', 'events', v_id::text, jsonb_build_object('name', p_name, 'date', p_date, 'venue', p_venue));

  -- Automatically broadcast an app notification to all members & admins
  insert into public.app_notifications (title, body, event_id, created_by)
  values (
    'New Event: ' || p_name,
    p_date || ' • ' || p_time || ' at ' || p_venue,
    v_id,
    auth.uid()
  );

  return v_id;
end;
$$;

create or replace function public.update_event_record(
  p_event_id uuid, p_name text, p_date text, p_time text, p_venue text, p_description text, p_status text
) returns void language plpgsql security definer as $$
declare
  v_perm text := case when p_status = 'cancelled' then 'can_cancel_event' else 'can_edit_event' end;
  v_old jsonb;
begin
  if not public.has_coadmin_perm(v_perm) then
    raise exception 'Permission denied';
  end if;
  select to_jsonb(e) into v_old from public.events e where id = p_event_id;
  update public.events
  set name = p_name, event_date = p_date, event_time = p_time, venue = p_venue,
      description = p_description, status = p_status, updated_at = now()
  where id = p_event_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, old_value, new_value)
  values (auth.uid()::text, public.current_user_role(),
    case when p_status = 'cancelled' then 'event_cancelled' else 'event_updated' end,
    'events', p_event_id::text, v_old, jsonb_build_object('name', p_name, 'status', p_status));
end;
$$;

create or replace function public.save_event_attendance(
  p_event_id uuid, p_event_name text, p_event_date text, p_mark_completed boolean, p_entries jsonb
) returns void language plpgsql security definer as $$
declare
  v_att_status text;
  v_entry jsonb;
  v_status text;
  v_type text;
begin
  if not public.has_coadmin_perm('can_take_attendance') then
    raise exception 'Permission denied';
  end if;
  select attendance_status into v_att_status from public.events where id = p_event_id;
  if v_att_status = 'completed' then
    raise exception 'Completed attendance can only be edited by Main Admin';
  end if;

  for v_entry in select * from jsonb_array_elements(p_entries) loop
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
      marked_at = now();
  end loop;

  update public.events
  set attendance_status = case when p_mark_completed then 'completed' else 'in_progress' end,
      status = case when p_mark_completed then 'completed' else status end,
      updated_at = now()
  where id = p_event_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, new_value)
  values (auth.uid()::text, public.current_user_role(), 'attendance_marked', 'events', p_event_id::text, jsonb_build_object('markCompleted', p_mark_completed));
end;
$$;

create or replace function public.edit_past_attendance_record(
  p_event_id uuid, p_member_id uuid, p_status text, p_attendance_type text, p_reason text
) returns void language plpgsql security definer as $$
declare
  v_old jsonb;
  v_type text;
begin
  if public.current_user_role() <> 'main_admin' then
    raise exception 'Only Main Admin can edit past attendance';
  end if;
  if length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'Reason is required';
  end if;
  v_type := case when p_status = 'present' then coalesce(p_attendance_type, 'offline') else null end;
  select jsonb_build_object('status', status, 'attendance_type', attendance_type) into v_old
  from public.attendance where event_id = p_event_id and member_id = p_member_id;

  update public.attendance
  set status = p_status, attendance_type = v_type, updated_by = auth.uid(), updated_at = now(), edit_reason = p_reason
  where event_id = p_event_id and member_id = p_member_id;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id, old_value, new_value, reason)
  values (auth.uid()::text, 'main_admin', 'attendance_edited', 'attendance', p_event_id::text || '_' || p_member_id::text,
    v_old, jsonb_build_object('status', p_status, 'attendance_type', v_type), p_reason);
end;
$$;

create or replace function public.export_full_backup_snapshot()
returns jsonb language plpgsql security definer as $$
declare
  v_members jsonb; v_events jsonb; v_attendance jsonb; v_consent jsonb;
begin
  if public.current_user_role() <> 'main_admin' then
    raise exception 'Only Main Admin can export backups';
  end if;
  select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v_members from public.members t;
  select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v_events from public.events t;
  select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v_attendance from public.attendance t;
  select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v_consent from public.whatsapp_consent t;

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id)
  values (auth.uid()::text, 'main_admin', 'backup_created', 'system', 'google_drive');

  return jsonb_build_object(
    'schemaVersion', 1,
    'exportedAt', now(),
    'recordCounts', jsonb_build_object(
      'members', jsonb_array_length(v_members),
      'events', jsonb_array_length(v_events),
      'attendance', jsonb_array_length(v_attendance)
    ),
    'collections', jsonb_build_object(
      'members', v_members,
      'events', v_events,
      'attendance', v_attendance,
      'whatsapp_consent', v_consent
    )
  );
end;
$$;

create or replace function public.restore_backup_snapshot(
  p_drive_file_id text, p_file_name text, p_snapshot jsonb
) returns void language plpgsql security definer as $$
begin
  if public.current_user_role() <> 'main_admin' then
    raise exception 'Only Main Admin can restore backups';
  end if;
  if (p_snapshot->>'schemaVersion')::int <> 1 then
    raise exception 'Invalid backup schema version';
  end if;

  insert into public.members select * from jsonb_populate_recordset(null::public.members, p_snapshot->'collections'->'members')
  on conflict (id) do update set
    full_name = excluded.full_name, mobile_number = excluded.mobile_number, email = excluded.email,
    photo_url = excluded.photo_url, notes = excluded.notes, status = excluded.status, updated_at = now();

  insert into public.events select * from jsonb_populate_recordset(null::public.events, p_snapshot->'collections'->'events')
  on conflict (id) do update set
    name = excluded.name, event_date = excluded.event_date, event_time = excluded.event_time,
    venue = excluded.venue, description = excluded.description, status = excluded.status,
    attendance_status = excluded.attendance_status, updated_at = now();

  insert into public.attendance select * from jsonb_populate_recordset(null::public.attendance, p_snapshot->'collections'->'attendance')
  on conflict (event_id, member_id) do update set
    status = excluded.status, attendance_type = excluded.attendance_type, updated_at = now();

  insert into public.whatsapp_consent select * from jsonb_populate_recordset(null::public.whatsapp_consent, p_snapshot->'collections'->'whatsapp_consent')
  on conflict (member_id) do update set
    has_consented = excluded.has_consented, method = excluded.method, consented_at = excluded.consented_at;

  insert into public.backup_logs (type, drive_file_id, file_name, status, performed_by)
  values ('restore', p_drive_file_id, p_file_name, 'success', auth.uid());

  insert into public.activity_logs (actor_uid, actor_role, action, target_collection, target_id)
  values (auth.uid()::text, 'main_admin', 'restore_performed', 'system', coalesce(p_drive_file_id, p_file_name));
end;
$$;

-- Storage bucket for Member Profile Photos
insert into storage.buckets (id, name, public)
values ('member-photos', 'member-photos', true)
on conflict (id) do nothing;

create policy "member_photos_public_read" on storage.objects for select
  using (bucket_id = 'member-photos');
create policy "member_photos_admin_write" on storage.objects for insert
  with check (bucket_id = 'member-photos' and (public.has_coadmin_perm('can_add_member') or public.has_coadmin_perm('can_edit_member')));
create policy "member_photos_admin_update" on storage.objects for update
  using (bucket_id = 'member-photos' and (public.has_coadmin_perm('can_add_member') or public.has_coadmin_perm('can_edit_member')));

-- Grant PostgREST & Edge Function role privileges (RLS still enforces row-level security)
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant all privileges on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to authenticated, service_role;
grant execute on all functions in schema public to authenticated, service_role;
grant execute on function public.resolve_login_email(text) to anon, authenticated;
grant execute on function public.log_security_event(text, text, text) to anon, authenticated;

-- Enable Supabase Realtime for live streams
alter publication supabase_realtime add table
  public.members,
  public.events,
  public.attendance,
  public.whatsapp_consent,
  public.activity_logs,
  public.backup_logs,
  public.users;

-- 11. Gallery Photos & Videos (for Mandal Gallery & Videos screens)
create table if not exists public.gallery_photos (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'photos' check (category in ('photos', 'events')),
  image_url text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.mandal_videos (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'featured' check (category in ('featured', 'kirtan', 'katha')),
  duration text not null default '10:00',
  subtitle text not null default 'Loyadham',
  youtube_url text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.gallery_photos enable row level security;
alter table public.mandal_videos enable row level security;

create policy "gallery_read" on public.gallery_photos for select
  using (public.current_user_role() is not null);
create policy "gallery_admin_write" on public.gallery_photos for all
  using (public.current_user_role() = 'main_admin')
  with check (public.current_user_role() = 'main_admin');

create policy "videos_read" on public.mandal_videos for select
  using (public.current_user_role() is not null);
create policy "videos_admin_write" on public.mandal_videos for all
  using (public.current_user_role() = 'main_admin')
  with check (public.current_user_role() = 'main_admin');

grant select, insert, update, delete on public.gallery_photos, public.mandal_videos to authenticated;
grant all privileges on public.gallery_photos, public.mandal_videos to service_role;
alter publication supabase_realtime add table public.gallery_photos, public.mandal_videos;

-- 12. Automatic App Notifications
create table if not exists public.app_notifications (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  event_id uuid references public.events(id) on delete cascade,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.app_notifications enable row level security;

create policy "notifications_read_all_active" on public.app_notifications for select
  using (public.current_user_role() is not null);
create policy "notifications_admin_insert" on public.app_notifications for insert
  with check (public.has_coadmin_perm('can_create_event') or public.has_coadmin_perm('can_prepare_reminders'));

grant select, insert on public.app_notifications to authenticated;
grant all privileges on public.app_notifications to service_role;
alter publication supabase_realtime add table public.app_notifications;
