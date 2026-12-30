-- 043_main_admin_single_device_lock.sql
-- Restricts `main_admin` to ONE active device at a time.
-- Logging in on a second device requires Email OTP verification, which then
-- claims `active_device_id` for the new device and signs out the old device.

alter table public.users
  add column if not exists active_device_id text;

create or replace function public.check_main_admin_device_lock(p_device_id text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_email text;
  v_active_device text;
  v_clean_device text := nullif(pg_catalog.btrim(coalesce(p_device_id, '')), '');
begin
  if v_uid is null then
    return jsonb_build_object('allowed', false, 'reason', 'unauthenticated');
  end if;

  select u.role, u.email, u.active_device_id
  into v_role, v_email, v_active_device
  from public.users u
  where u.id = v_uid
    and u.status = 'active'
  limit 1;

  if v_role is null then
    return jsonb_build_object('allowed', false, 'reason', 'inactive');
  end if;

  -- Co-Admin and Members are never restricted by Main Admin single-device lock
  if v_role <> 'main_admin' then
    return jsonb_build_object('allowed', true);
  end if;

  if v_clean_device is null then
    return jsonb_build_object('allowed', false, 'reason', 'missing_device_id');
  end if;

  if v_active_device is null or v_active_device = '' then
    update public.users
    set active_device_id = v_clean_device,
        updated_at = pg_catalog.now()
    where id = v_uid;
    return jsonb_build_object('allowed', true, 'email', coalesce(v_email, ''));
  end if;

  if v_active_device = v_clean_device then
    return jsonb_build_object('allowed', true, 'email', coalesce(v_email, ''));
  end if;

  return jsonb_build_object(
    'allowed', false,
    'reason', 'different_device',
    'email', coalesce(v_email, '')
  );
end;
$$;

create or replace function public.claim_main_admin_device_after_otp(p_device_id text)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_clean_device text := nullif(pg_catalog.btrim(coalesce(p_device_id, '')), '');
begin
  if v_uid is null or v_role <> 'main_admin' then
    raise exception 'Unauthorized';
  end if;
  if v_clean_device is null then
    raise exception 'Device ID is required';
  end if;

  update public.users
  set active_device_id = v_clean_device,
      updated_at = pg_catalog.now()
  where id = v_uid;
end;
$$;

create or replace function public.release_main_admin_device_lock(p_device_id text)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.current_user_role();
  v_clean_device text := nullif(pg_catalog.btrim(coalesce(p_device_id, '')), '');
begin
  if v_uid is null or v_role <> 'main_admin' then
    return;
  end if;

  update public.users
  set active_device_id = null,
      updated_at = pg_catalog.now()
  where id = v_uid
    and (v_clean_device is null or active_device_id = v_clean_device);
end;
$$;

revoke all on function public.check_main_admin_device_lock(text) from public;
grant execute on function public.check_main_admin_device_lock(text) to anon, authenticated, service_role;

revoke all on function public.claim_main_admin_device_after_otp(text) from public;
grant execute on function public.claim_main_admin_device_after_otp(text) to anon, authenticated, service_role;

revoke all on function public.release_main_admin_device_lock(text) from public;
grant execute on function public.release_main_admin_device_lock(text) to anon, authenticated, service_role;
