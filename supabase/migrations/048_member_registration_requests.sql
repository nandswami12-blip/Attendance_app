-- 048_member_registration_requests.sql
-- Allows prospective members to submit registration requests from the Login screen,
-- and Main Admin to review, approve, or reject them.

create table if not exists public.member_registration_requests (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  mobile_number text not null,
  vibhag text not null default 'A' check (vibhag in ('A', 'B')),
  address text not null default '',
  date_of_birth text not null default '',
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create index if not exists idx_member_reg_requests_status
  on public.member_registration_requests (status, created_at desc);

alter table public.member_registration_requests enable row level security;

drop policy if exists reg_requests_admin_all on public.member_registration_requests;
create policy reg_requests_admin_all on public.member_registration_requests
for all
to authenticated
using (public.current_user_role() = 'main_admin')
with check (public.current_user_role() = 'main_admin');

grant select, update, delete on public.member_registration_requests to authenticated;
grant all privileges on public.member_registration_requests to service_role;

create or replace function public.submit_member_registration_request(
  p_full_name text,
  p_mobile_number text,
  p_vibhag text default 'A',
  p_address text default '',
  p_date_of_birth text default ''
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_name text := pg_catalog.btrim(coalesce(p_full_name, ''));
  v_mobile text := pg_catalog.regexp_replace(coalesce(p_mobile_number, ''), '[^0-9]', '', 'g');
  v_vibhag text := case when upper(pg_catalog.btrim(coalesce(p_vibhag, 'A'))) = 'B' then 'B' else 'A' end;
begin
  if length(v_name) < 2 then
    raise exception 'Please enter full name';
  end if;
  if length(v_mobile) < 10 then
    raise exception 'Please enter valid 10-digit mobile number';
  end if;
  if length(v_mobile) > 10 then
    v_mobile := right(v_mobile, 10);
  end if;

  if exists (
    select 1 from public.members
    where mobile_number = v_mobile
  ) then
    raise exception 'Mobile number is already registered';
  end if;

  if exists (
    select 1 from public.member_registration_requests
    where mobile_number = v_mobile and status = 'pending'
  ) then
    raise exception 'Registration request is already pending approval';
  end if;

  insert into public.member_registration_requests (
    full_name,
    mobile_number,
    vibhag,
    address,
    date_of_birth,
    status
  )
  values (
    v_name,
    v_mobile,
    v_vibhag,
    pg_catalog.btrim(coalesce(p_address, '')),
    pg_catalog.btrim(coalesce(p_date_of_birth, '')),
    'pending'
  );
end;
$$;

revoke all on function public.submit_member_registration_request(text, text, text, text, text) from public;
grant execute on function public.submit_member_registration_request(text, text, text, text, text) to anon, authenticated, service_role;
