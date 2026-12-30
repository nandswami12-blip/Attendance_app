-- 034_permanent_42501_rls_grants_all_tables.sql
-- Permanent fix for `code: 42501, permission denied for table ... / function ...`
-- across ALL public tables when Supabase briefly connects as `anon` during
-- token refresh, app resume, or realtime reconnect.
-- Note: Every table below already has Row Level Security (RLS) enabled, so `anon`
-- still receives 0 rows on protected tables instead of throwing 42501.

grant usage on schema public to anon, authenticated, service_role;

do $$
declare
  r record;
begin
  for r in
    select c.relname as table_name
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind = 'r'
      and c.relrowsecurity = true
  loop
    execute format('grant select on table public.%I to anon, authenticated;', r.table_name);
  end loop;
end $$;

grant execute on function public.current_user_vibhag() to public, anon, authenticated, service_role;
grant execute on function public.current_user_role() to public, anon, authenticated, service_role;
grant execute on function public.current_user_member_id() to public, anon, authenticated, service_role;
grant execute on function public.has_coadmin_perm(text) to public, anon, authenticated, service_role;
