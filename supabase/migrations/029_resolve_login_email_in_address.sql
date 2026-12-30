-- 029_resolve_login_email_in_address.sql
-- Fixes email login when a member's personal email (e.g. @gmail.com) was stored
-- in `members.address` during Excel import while their Supabase Auth email is
-- `<mobile>@loyadham.app`.

create or replace function public.resolve_login_account(p_identifier text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  v_raw text := btrim(coalesce(p_identifier, ''));
  v_digits text;
  v_email text;
  v_status text;
  v_role text;
begin
  if length(v_raw) = 0 then
    return jsonb_build_object('found', false);
  end if;

  if position('@' in v_raw) > 0 then
    -- 1. Check public.users by users.email or auth.users.email
    select lower(au.email), u.status, u.role
    into v_email, v_status, v_role
    from public.users u
    join auth.users au on au.id = u.id
    where lower(coalesce(u.email, '')) = lower(v_raw)
       or lower(coalesce(au.email, '')) = lower(v_raw)
    order by (u.status = 'active') desc
    limit 1;

    -- 2. Fallback: check public.members.email, public.members.address, or auth.users.email
    if v_email is null then
      select lower(au.email), m.status, coalesce(u.role, 'member')
      into v_email, v_status, v_role
      from public.members m
      left join public.users u on u.member_id = m.id or u.id = m.uid
      join auth.users au on au.id = coalesce(m.uid, u.id)
      where lower(coalesce(m.email, '')) = lower(v_raw)
         or lower(btrim(coalesce(m.address, ''))) = lower(v_raw)
         or lower(coalesce(au.email, '')) = lower(v_raw)
      order by (m.status = 'active') desc
      limit 1;
    end if;
  else
    v_digits := right(regexp_replace(v_raw, '[^0-9]', '', 'g'), 10);
    if length(v_digits) < 10 then
      return jsonb_build_object('found', false);
    end if;

    select lower(au.email), u.status, u.role
    into v_email, v_status, v_role
    from public.users u
    join auth.users au on au.id = u.id
    where right(regexp_replace(coalesce(u.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
    order by (u.status = 'active') desc
    limit 1;

    if v_email is null then
      select lower(au.email), m.status, coalesce(u.role, 'member')
      into v_email, v_status, v_role
      from public.members m
      left join public.users u on u.member_id = m.id or u.id = m.uid
      join auth.users au on au.id = coalesce(m.uid, u.id)
      where right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
      order by (m.status = 'active') desc
      limit 1;
    end if;
  end if;

  if v_email is null then
    return jsonb_build_object('found', false);
  end if;

  return jsonb_build_object(
    'found', true,
    'active', lower(coalesce(v_status, 'active')) = 'active',
    'email', v_email,
    'role', coalesce(v_role, 'member')
  );
end;
$$;

revoke all on function public.resolve_login_account(text) from public;
grant execute on function public.resolve_login_account(text) to anon, authenticated;
