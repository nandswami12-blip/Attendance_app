-- 031_main_admin_contact_rpc.sql
-- Exposes only Main Admin's public display name & mobile number so members
-- without a registered email on Forgot Password can contact Main Admin directly.

create or replace function public.get_main_admin_contact()
returns jsonb
language sql
stable
security definer
set search_path = pg_catalog, public, pg_temp
as $$
  select coalesce(
    (
      select jsonb_build_object(
        'name', coalesce(nullif(btrim(u.name), ''), 'Main Admin'),
        'mobile_number', coalesce(btrim(u.mobile_number), '')
      )
      from public.users u
      where u.role = 'main_admin'
        and u.status = 'active'
        and coalesce(btrim(u.mobile_number), '') <> ''
      order by u.created_at asc
      limit 1
    ),
    jsonb_build_object('name', 'Main Admin', 'mobile_number', '')
  );
$$;

revoke all on function public.get_main_admin_contact() from public;
grant execute on function public.get_main_admin_contact() to anon, authenticated;
