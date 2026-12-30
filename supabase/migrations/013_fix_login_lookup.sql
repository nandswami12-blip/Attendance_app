-- ============================================================================
-- Migration 013: Fix Mobile-Number Login Email Resolution & Sync Users Table
-- 1. Backfills/syncs public.users rows from public.members + auth.users so
--    mobile & email login work for every existing member.
-- 2. Updates resolve_login_email() to match normalized last-10-digit mobile
--    numbers and return the authoritative email from auth.users.
-- ============================================================================

insert into public.users (id, role, member_id, name, mobile_number, email, vibhag, status)
select
  m.uid,
  coalesce(u.role, 'member'),
  m.id,
  m.full_name,
  right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10),
  coalesce(au.email, m.email),
  coalesce(m.vibhag, 'A'),
  m.status
from public.members m
join auth.users au on au.id = m.uid
left join public.users u on u.id = m.uid
where m.uid is not null
on conflict (id) do update set
  member_id = excluded.member_id,
  name = excluded.name,
  mobile_number = excluded.mobile_number,
  email = excluded.email,
  vibhag = excluded.vibhag,
  status = excluded.status,
  updated_at = now();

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

  -- 1. Check active users joined with auth.users for authoritative Auth email
  select au.email
  into v_email
  from public.users u
  join auth.users au on au.id = u.id
  where right(regexp_replace(coalesce(u.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_digits
    and u.status = 'active'
  limit 1;

  if v_email is not null then
    return v_email;
  end if;

  -- 2. Fallback: check active members joined with auth.users
  select au.email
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
