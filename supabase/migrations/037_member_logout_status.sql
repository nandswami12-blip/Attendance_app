-- 037_member_logout_status.sql
-- Marks a member as `logged_out` (`app_installed = false, app_platform = 'logged_out'`)
-- when they explicitly log out of the app, so Admins can distinguish between:
--   • Active & Logged In (`app_installed = true`)
--   • Logged Out (`app_installed = false, app_platform = 'logged_out'`)
--   • Uninstalled (`app_installed = false, app_platform = 'uninstalled'`)
--   • Never Installed (`app_installed = false, app_platform is null`)

create or replace function public.mark_member_logged_out()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member_id uuid;
begin
  if v_uid is null then
    return;
  end if;

  v_member_id := public.current_user_member_id();
  if v_member_id is null then
    select u.member_id
    into v_member_id
    from public.users u
    where u.id = v_uid
    limit 1;
  end if;

  if v_member_id is null then
    return;
  end if;

  update public.members
  set
    app_installed = false,
    app_platform = 'logged_out',
    updated_at = pg_catalog.now()
  where id = v_member_id;
end;
$$;

revoke all on function public.mark_member_logged_out() from public, anon;
grant execute on function public.mark_member_logged_out() to authenticated;
