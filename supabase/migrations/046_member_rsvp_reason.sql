-- 046_member_rsvp_reason.sql
-- Adds optional leave reason to event_rsvps and updates upsert_event_rsvp RPC

alter table public.event_rsvps
  add column if not exists reason text;

drop function if exists public.upsert_event_rsvp(uuid, text);

create or replace function public.upsert_event_rsvp(
  p_event_id uuid,
  p_status text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid := public.current_user_member_id();
  v_clean_status text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_status, '')));
  v_clean_reason text := nullif(pg_catalog.btrim(coalesce(p_reason, '')), '');
begin
  if v_uid is null or v_member_id is null then
    raise exception 'Unauthorized';
  end if;
  if v_clean_status not in ('yes', 'no') then
    raise exception 'Invalid RSVP status';
  end if;
  if v_clean_status = 'yes' then
    v_clean_reason := null;
  end if;

  insert into public.event_rsvps (event_id, member_id, status, reason, updated_at)
  values (p_event_id, v_member_id, v_clean_status, v_clean_reason, pg_catalog.now())
  on conflict (event_id, member_id)
  do update set
    status = excluded.status,
    reason = excluded.reason,
    updated_at = pg_catalog.now();
end;
$$;

revoke all on function public.upsert_event_rsvp(uuid, text, text) from public;
grant execute on function public.upsert_event_rsvp(uuid, text, text) to anon, authenticated, service_role;
