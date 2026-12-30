-- 047_member_niyam_logs.sql
-- Syncs member daily Niyam check-ins so Main Admin and Co-Admin can track daily compliance.

create table if not exists public.member_niyam_logs (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  log_date date not null,
  completed_keys text[] not null default '{}',
  total_items integer not null default 6,
  updated_at timestamptz not null default now(),
  unique (member_id, log_date)
);

create index if not exists idx_member_niyam_logs_date
  on public.member_niyam_logs (log_date desc, member_id);

alter table public.member_niyam_logs enable row level security;

drop policy if exists member_niyam_logs_select on public.member_niyam_logs;
create policy member_niyam_logs_select on public.member_niyam_logs
for select
to authenticated
using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and exists (
      select 1 from public.members m
      where m.id = member_niyam_logs.member_id
        and m.vibhag = public.current_user_vibhag()
    )
  )
  or member_id = public.current_user_member_id()
);

drop policy if exists member_niyam_logs_write_own on public.member_niyam_logs;
create policy member_niyam_logs_write_own on public.member_niyam_logs
for all
to authenticated
using (member_id = public.current_user_member_id())
with check (member_id = public.current_user_member_id());

grant select, insert, update on public.member_niyam_logs to authenticated;
grant all privileges on public.member_niyam_logs to service_role;

create or replace function public.upsert_member_niyam_log(
  p_log_date date,
  p_completed_keys text[],
  p_total_items integer default 6
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid := public.current_user_member_id();
begin
  if v_uid is null or v_member_id is null then
    raise exception 'Unauthorized';
  end if;

  insert into public.member_niyam_logs (
    member_id,
    log_date,
    completed_keys,
    total_items,
    updated_at
  )
  values (
    v_member_id,
    coalesce(p_log_date, current_date),
    coalesce(p_completed_keys, '{}'),
    greatest(1, coalesce(p_total_items, 6)),
    pg_catalog.now()
  )
  on conflict (member_id, log_date)
  do update set
    completed_keys = excluded.completed_keys,
    total_items = excluded.total_items,
    updated_at = pg_catalog.now();
end;
$$;

revoke all on function public.upsert_member_niyam_log(date, text[], integer) from public;
grant execute on function public.upsert_member_niyam_log(date, text[], integer) to authenticated, service_role;
