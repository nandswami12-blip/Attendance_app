-- ============================================================================
-- Migration 012: Event Banner Photo Support
-- Adds banner_url column to public.events and a secure RPC to update it.
-- ============================================================================

alter table public.events
  add column if not exists banner_url text not null default '';

create or replace function public.set_event_banner_url(
  p_event_id uuid,
  p_banner_url text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_role text;
begin
  v_role := public.current_user_role();
  if v_role is null or v_role not in ('main_admin', 'co_admin') then
    raise exception 'Forbidden';
  end if;

  if v_role = 'co_admin' and not (
    public.has_coadmin_perm('can_create_event')
    or public.has_coadmin_perm('can_edit_event')
  ) then
    raise exception 'Forbidden';
  end if;

  update public.events
  set
    banner_url = coalesce(btrim(p_banner_url), ''),
    updated_at = now()
  where id = p_event_id;
end;
$$;

revoke all on function public.set_event_banner_url(uuid, text) from public, anon;
grant execute on function public.set_event_banner_url(uuid, text) to authenticated;
