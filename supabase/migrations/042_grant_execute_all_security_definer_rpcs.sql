-- 042_grant_execute_all_security_definer_rpcs.sql
-- Permanently prevents `code: 42501 permission denied for function ...` across
-- ALL public SECURITY DEFINER RPCs (including `assign_seva_duty`, chat, members,
-- events, and attendance RPCs) during brief token refresh / reconnect windows.
-- Every SECURITY DEFINER RPC enforces auth.uid() / current_user_role() internally.

do $$
declare
  r record;
begin
  for r in
    select
      n.nspname as schema_name,
      p.proname as func_name,
      pg_get_function_identity_arguments(p.oid) as args
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosecdef = true
      and p.prokind = 'f'
  loop
    execute format(
      'grant execute on function %I.%I(%s) to anon, authenticated, service_role;',
      r.schema_name,
      r.func_name,
      r.args
    );
  end loop;
end $$;
