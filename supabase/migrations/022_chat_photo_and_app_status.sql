-- ============================================================================
-- Migration 022: Member/Admin Chat Face Photos + App Install Status Tracking
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive & backward-compatible migration:
-- 1. Adds `chat_photo_url`, `app_installed`, `last_app_active_at`, `app_platform`
--    on `public.members`.
-- 2. Backfills `app_installed = true` for members who already registered a push
--    token or have signed into the app before.
-- 3. Adds `admin_chat_avatar` entry in `public.app_config` + RPC so Main Admin /
--    authorized Co-Admin can set Admin/Mandal's chat face photo too.
-- 4. Allows authenticated Members (for their own face/chat photo) and
--    Admins/authorized Co-Admins to upload & save chat face photos safely.
-- 5. Tracks app installation/activity automatically via `mark_member_app_installed`
--    and `upsert_push_token`.
-- ============================================================================

-- 1. Extend public.members columns
alter table public.members
  add column if not exists chat_photo_url text default '',
  add column if not exists app_installed boolean not null default false,
  add column if not exists last_app_active_at timestamptz,
  add column if not exists app_platform text default '';

-- 2. Backfill existing members who already have the app installed / signed in
update public.members m
set
  app_installed = true,
  last_app_active_at = coalesce(
    m.last_app_active_at,
    (
      select max(t.updated_at)
      from public.user_push_tokens t
      where t.user_id = m.uid
    ),
    (
      select au.last_sign_in_at
      from auth.users au
      where au.id = m.uid
    ),
    pg_catalog.now()
  ),
  app_platform = coalesce(
    nullif(m.app_platform, ''),
    (
      select t.platform
      from public.user_push_tokens t
      where t.user_id = m.uid
      order by t.updated_at desc
      limit 1
    ),
    'android'
  )
where m.uid is not null
  and (
    exists (select 1 from public.user_push_tokens t where t.user_id = m.uid)
    or exists (
      select 1 from auth.users au
      where au.id = m.uid and au.last_sign_in_at is not null
    )
  );

-- 3. Storage policies so both Members (self) & Admins/Co-Admins can upload face/chat photos
do $$
begin
  execute 'drop policy if exists "member_photos_self_chat_insert" on storage.objects';
  execute $p$
    create policy "member_photos_self_chat_insert" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'member-photos'
      and (
        public.current_user_role() = 'main_admin'
        or public.has_coadmin_perm('can_add_member')
        or public.has_coadmin_perm('can_edit_member')
        or public.has_coadmin_perm('can_reply_to_member_chats')
        or (
          public.current_user_member_id() is not null
          and name like (public.current_user_member_id()::text || '/%')
        )
        or name like ('chat_profiles/' || auth.uid()::text || '/%')
      )
    )
  $p$;

  execute 'drop policy if exists "member_photos_self_chat_update" on storage.objects';
  execute $p$
    create policy "member_photos_self_chat_update" on storage.objects
    for update to authenticated
    using (
      bucket_id = 'member-photos'
      and (
        public.current_user_role() = 'main_admin'
        or public.has_coadmin_perm('can_add_member')
        or public.has_coadmin_perm('can_edit_member')
        or public.has_coadmin_perm('can_reply_to_member_chats')
        or (
          public.current_user_member_id() is not null
          and name like (public.current_user_member_id()::text || '/%')
        )
        or name like ('chat_profiles/' || auth.uid()::text || '/%')
      )
    )
  $p$;
exception when others then
  raise warning '[022] storage policy setup skipped: %', sqlerrm;
end $$;

-- 4. RPC: Allow Member (own) OR Admin / authorized Co-Admin to set/clear chat face photo
create or replace function public.update_member_chat_photo(
  p_photo_url text,
  p_member_id uuid default null,
  p_update_id_photo boolean default false
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_self_member_id uuid;
  v_target_member_id uuid;
  v_url text := trim(coalesce(p_photo_url, ''));
begin
  if v_uid is null then
    raise exception 'Unauthenticated';
  end if;

  v_role := public.current_user_role();
  select coalesce(
    public.current_user_member_id(),
    (select m.id from public.members m where m.uid = v_uid limit 1)
  ) into v_self_member_id;

  if v_role = 'member' then
    if v_self_member_id is null then
      raise exception 'Member profile not linked';
    end if;
    if p_member_id is not null and p_member_id <> v_self_member_id then
      raise exception 'Forbidden: can only update your own photo';
    end if;
    v_target_member_id := v_self_member_id;
  elsif v_role = 'main_admin'
     or (
       v_role = 'co_admin'
       and (
         public.has_coadmin_perm('can_edit_member')
         or public.has_coadmin_perm('can_add_member')
         or public.has_coadmin_perm('can_reply_to_member_chats')
       )
     ) then
    v_target_member_id := coalesce(p_member_id, v_self_member_id);
    if v_target_member_id is null then
      raise exception 'Member ID is required';
    end if;
  else
    raise exception 'Forbidden';
  end if;

  update public.members
  set
    chat_photo_url = v_url,
    photo_url = case
      when v_url <> '' and (coalesce(p_update_id_photo, false) or coalesce(trim(photo_url), '') = '')
        then v_url
      else photo_url
    end,
    updated_at = pg_catalog.now()
  where id = v_target_member_id;

  if not found then
    raise exception 'Member not found';
  end if;

  return jsonb_build_object(
    'member_id', v_target_member_id,
    'chat_photo_url', v_url
  );
end;
$$;

revoke all on function public.update_member_chat_photo(text, uuid, boolean) from public, anon;
grant execute on function public.update_member_chat_photo(text, uuid, boolean) to authenticated;

-- 5. Admin / Mandal Chat Avatar config in public.app_config
create table if not exists public.app_config (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default pg_catalog.now()
);

insert into public.app_config (key, value)
values ('admin_chat_avatar', '{"photo_url": ""}'::jsonb)
on conflict (key) do nothing;

create or replace function public.set_admin_chat_photo(
  p_photo_url text default ''
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_url text := trim(coalesce(p_photo_url, ''));
begin
  if v_uid is null then
    raise exception 'Unauthenticated';
  end if;

  if not (
    v_role = 'main_admin'
    or (v_role = 'co_admin' and public.has_coadmin_perm('can_reply_to_member_chats'))
  ) then
    raise exception 'Forbidden';
  end if;

  insert into public.app_config (key, value, updated_at)
  values (
    'admin_chat_avatar',
    jsonb_build_object('photo_url', v_url, 'updated_by', v_uid),
    pg_catalog.now()
  )
  on conflict (key) do update set
    value = excluded.value,
    updated_at = pg_catalog.now();

  return jsonb_build_object('photo_url', v_url);
end;
$$;

revoke all on function public.set_admin_chat_photo(text) from public, anon;
grant execute on function public.set_admin_chat_photo(text) to authenticated;

-- 6. RPC: Mark current signed-in Member's phone app as installed & active
create or replace function public.mark_member_app_installed(
  p_platform text default 'android'
) returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid;
  v_platform text := lower(trim(coalesce(p_platform, 'android')));
begin
  if v_uid is null then
    return;
  end if;

  if v_platform not in ('android', 'ios', 'web') then
    v_platform := 'android';
  end if;

  select coalesce(
    public.current_user_member_id(),
    (select m.id from public.members m where m.uid = v_uid limit 1)
  ) into v_member_id;

  if v_member_id is not null then
    update public.members
    set
      app_installed = true,
      last_app_active_at = pg_catalog.now(),
      app_platform = v_platform
    where id = v_member_id;
  end if;
end;
$$;

revoke all on function public.mark_member_app_installed(text) from public, anon;
grant execute on function public.mark_member_app_installed(text) to authenticated;

-- 7. Also keep app_installed synced whenever upsert_push_token runs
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
  v_member_id uuid;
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

  select coalesce(
    public.current_user_member_id(),
    (select m.id from public.members m where m.uid = v_uid limit 1)
  ) into v_member_id;

  if v_member_id is not null then
    update public.members
    set
      app_installed = true,
      last_app_active_at = pg_catalog.now(),
      app_platform = v_platform
    where id = v_member_id;
  end if;
end;
$$;
