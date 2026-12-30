-- ============================================================================
-- Migration 015: Complete Password Reset Support (Main Admin, Co-Admin, Member)
-- NAND KISHOR MANDAL LOYADHAM
--
-- Adds rate-limited RPC request_admin_password_reset(p_identifier) so a
-- logged-out Member or Co-Admin who forgot their password or has no email
-- access can send an instant reset request alert to Main Admin.
-- ============================================================================

create or replace function public.request_admin_password_reset(
  p_identifier text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  v_raw text := btrim(coalesce(p_identifier, ''));
  v_digits text;
  v_user_id uuid;
  v_role text;
  v_name text;
  v_mobile text;
  v_email text;
  v_recent_exists boolean := false;
  v_role_label text;
begin
  if length(v_raw) = 0 then
    return jsonb_build_object('found', false);
  end if;

  if position('@' in v_raw) > 0 then
    select u.id, u.role, u.name, coalesce(u.mobile_number, ''), lower(coalesce(au.email, u.email, ''))
    into v_user_id, v_role, v_name, v_mobile, v_email
    from public.users u
    left join auth.users au on au.id = u.id
    where u.status = 'active'
      and (lower(coalesce(u.email, '')) = lower(v_raw) or lower(coalesce(au.email, '')) = lower(v_raw))
    limit 1;
  else
    v_digits := right(regexp_replace(v_raw, '[^0-9]', '', 'g'), 10);
    if length(v_digits) < 10 then
      return jsonb_build_object('found', false);
    end if;

    select u.id, u.role, u.name, coalesce(u.mobile_number, v_digits), lower(coalesce(au.email, u.email, ''))
    into v_user_id, v_role, v_name, v_mobile, v_email
    from public.users u
    left join auth.users au on au.id = u.id
    where u.status = 'active'
      and right(regexp_replace(coalesce(u.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
    limit 1;

    if v_user_id is null then
      select m.uid, 'member', m.full_name, coalesce(m.mobile_number, v_digits), lower(coalesce(au.email, m.email, ''))
      into v_user_id, v_role, v_name, v_mobile, v_email
      from public.members m
      left join auth.users au on au.id = m.uid
      where m.status = 'active'
        and m.uid is not null
        and right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
      limit 1;
    end if;
  end if;

  if v_user_id is null then
    return jsonb_build_object('found', false);
  end if;

  -- Rate-limit duplicate reset alerts per user to once every 10 minutes
  select exists (
    select 1
    from public.activity_logs al
    where al.action = 'password_reset_admin_requested'
      and al.target_id = v_user_id::text
      and al.created_at > now() - interval '10 minutes'
  ) into v_recent_exists;

  if not v_recent_exists then
    v_role_label := case v_role
      when 'main_admin' then 'મુખ્ય એડમિન'
      when 'co_admin' then 'સહ-એડમિન'
      else 'સભ્ય'
    end;

    insert into public.app_notifications (title, body)
    values (
      '🔑 પાસવર્ડ રિસેટ વિનંતી: ' || coalesce(nullif(btrim(v_name), ''), v_mobile),
      v_role_label || ' (' || coalesce(nullif(v_mobile, ''), v_email) || ') એ નવો પાસવર્ડ સેટ કરવાની વિનંતી મોકલી છે.'
    );

    insert into public.activity_logs (
      actor_uid, actor_role, action, target_collection, target_id, reason
    )
    values (
      'anonymous', coalesce(v_role, 'member'), 'password_reset_admin_requested',
      'users', v_user_id::text, 'Requested via Forgot Password screen'
    );
  end if;

  return jsonb_build_object(
    'found', true,
    'role', coalesce(v_role, 'member'),
    'rate_limited', v_recent_exists
  );
end;
$$;

revoke all on function public.request_admin_password_reset(text) from public;
grant execute on function public.request_admin_password_reset(text) to anon, authenticated;
