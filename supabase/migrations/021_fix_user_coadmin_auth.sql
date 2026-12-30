-- ============================================================================
-- Migration 021: Fix User & Co-Admin Login, Mobile/Email Lookup, Email Confirmation,
--                Users/Members Sync, and Missing Co-Admin Permissions
-- NAND KISHOR MANDAL LOYADHAM
--
-- Safe, idempotent migration (PostgreSQL / Supabase SQL Editor).
-- ============================================================================

-- 1. Confirm any unconfirmed auth.users so password login never fails with
--    "Email not confirmed" for admin-created / imported members & co-admins.
update auth.users
set email_confirmed_at = coalesce(email_confirmed_at, now())
where email_confirmed_at is null;

-- 2. Normalize mobile numbers to clean 10-digit strings in public.members and public.users
--    (safely skips if normalization would collide with another row).
do $$
declare
  r record;
  v_norm text;
begin
  for r in
    select id, mobile_number
    from public.members
    where mobile_number is not null
      and mobile_number <> right(regexp_replace(mobile_number, '[^0-9]', '', 'g'), 10)
      and length(regexp_replace(mobile_number, '[^0-9]', '', 'g')) >= 10
  loop
    v_norm := right(regexp_replace(r.mobile_number, '[^0-9]', '', 'g'), 10);
    begin
      update public.members
      set mobile_number = v_norm,
          updated_at = now()
      where id = r.id;
    exception when unique_violation then
      raise warning '[021] Skipping member mobile normalization for % (conflict with %)', r.id, v_norm;
    end;
  end loop;
end $$;

update public.users
set mobile_number = right(regexp_replace(mobile_number, '[^0-9]', '', 'g'), 10),
    updated_at = now()
where mobile_number is not null
  and length(regexp_replace(mobile_number, '[^0-9]', '', 'g')) >= 10
  and mobile_number <> right(regexp_replace(mobile_number, '[^0-9]', '', 'g'), 10);

-- 3. Repair/sync public.users rows from public.members + auth.users
--    (preserves existing main_admin / co_admin roles).
insert into public.users (id, role, member_id, name, mobile_number, email, vibhag, status)
select
  m.uid,
  coalesce(u.role, 'member'),
  m.id,
  m.full_name,
  right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10),
  lower(coalesce(nullif(btrim(au.email), ''), m.email)),
  case when upper(coalesce(m.vibhag, 'A')) = 'B' then 'B' else 'A' end,
  case when lower(coalesce(m.status, 'active')) = 'inactive' then 'inactive' else 'active' end
from public.members m
join auth.users au on au.id = m.uid
left join public.users u on u.id = m.uid
where m.uid is not null
on conflict (id) do update set
  member_id = excluded.member_id,
  name = excluded.name,
  mobile_number = case
    when length(excluded.mobile_number) >= 10 then excluded.mobile_number
    else public.users.mobile_number
  end,
  email = excluded.email,
  vibhag = excluded.vibhag,
  status = excluded.status,
  updated_at = now();

-- Also ensure existing users always mirror authoritative auth.users.email
update public.users u
set email = lower(au.email),
    updated_at = now()
from auth.users au
where au.id = u.id
  and au.email is not null
  and lower(coalesce(u.email, '')) <> lower(au.email);

-- 4. Ensure every co_admin has a roles_permissions row so RLS has_coadmin_perm()
--    never denies access due to a missing permissions row.
insert into public.roles_permissions (user_id)
select u.id
from public.users u
where u.role = 'co_admin'
on conflict (user_id) do nothing;

-- 5. Keep resolve_login_email backward-compatible
create or replace function public.resolve_login_email(p_mobile text)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  v_digits text;
  v_email text;
begin
  v_digits := right(regexp_replace(coalesce(p_mobile, ''), '[^0-9]', '', 'g'), 10);
  if length(v_digits) < 10 then
    return null;
  end if;

  select lower(au.email)
  into v_email
  from public.users u
  join auth.users au on au.id = u.id
  where right(regexp_replace(coalesce(u.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
    and u.status = 'active'
  limit 1;

  if v_email is not null then
    return v_email;
  end if;

  select lower(au.email)
  into v_email
  from public.members m
  join auth.users au on au.id = m.uid
  where right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
    and m.status = 'active'
  limit 1;

  return v_email;
end;
$$;

revoke all on function public.resolve_login_email(text) from public;
grant execute on function public.resolve_login_email(text) to anon, authenticated;

-- 6. Unified login resolver for BOTH mobile number and email (handles active/inactive
--    distinction and mismatches between members.email / users.email and auth.users.email).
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
    -- Check public.users by users.email or auth.users.email
    select lower(au.email), u.status, u.role
    into v_email, v_status, v_role
    from public.users u
    join auth.users au on au.id = u.id
    where lower(coalesce(u.email, '')) = lower(v_raw)
       or lower(coalesce(au.email, '')) = lower(v_raw)
    order by (u.status = 'active') desc
    limit 1;

    -- Fallback: check public.members.email joined with auth.users
    if v_email is null then
      select lower(au.email), m.status, coalesce(u.role, 'member')
      into v_email, v_status, v_role
      from public.members m
      join auth.users au on au.id = m.uid
      left join public.users u on u.id = m.uid
      where lower(coalesce(m.email, '')) = lower(v_raw)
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
      join auth.users au on au.id = m.uid
      left join public.users u on u.id = m.uid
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
