-- 041_sync_logged_out_members.sql
-- Permanent automatic sync between `auth.sessions` and `public.members.app_installed`.
-- Whenever Admin / Co-Admin loads or refreshes the Members list, this RPC ensures
-- any member with no active Supabase Auth session is marked `logged_out`
-- (even if they logged out on an older APK, cleared app data, or their session expired).

create or replace function public.sync_member_app_statuses()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_role text := public.current_user_role();
begin
  if v_role not in ('main_admin', 'co_admin') then
    return;
  end if;

  update public.members m
  set
    app_installed = false,
    app_platform = 'logged_out',
    updated_at = pg_catalog.now()
  where m.app_installed = true
    and not exists (
      select 1
      from public.users u
      join auth.sessions s on s.user_id = u.id
      where u.member_id = m.id
        and (s.not_after is null or s.not_after > pg_catalog.now())
    );
exception
  when insufficient_privilege then
    -- Safely ignore if auth.sessions is restricted on a custom Postgres role
    null;
end;
$$;

revoke all on function public.sync_member_app_statuses() from public;
grant execute on function public.sync_member_app_statuses() to anon, authenticated, service_role;

-- Also run once immediately for all existing members
update public.members m
set
  app_installed = false,
  app_platform = 'logged_out',
  updated_at = pg_catalog.now()
where m.app_installed = true
  and not exists (
    select 1
    from public.users u
    join auth.sessions s on s.user_id = u.id
    where u.member_id = m.id
      and (s.not_after is null or s.not_after > pg_catalog.now())
  );
