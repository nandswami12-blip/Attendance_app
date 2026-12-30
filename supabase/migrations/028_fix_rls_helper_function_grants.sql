-- 028_fix_rls_helper_function_grants.sql
-- Fixes: PostgrestException(message: permission denied for function current_user_vibhag, code: 42501)
-- RLS policies on members, events, and attendance reference helper functions;
-- granting execute to anon & authenticated ensures PostgreSQL never throws 42501
-- during session restore, token refresh, or realtime reconnects.

grant execute on function public.current_user_vibhag() to public, anon, authenticated, service_role;
grant execute on function public.current_user_role() to public, anon, authenticated, service_role;
grant execute on function public.current_user_member_id() to public, anon, authenticated, service_role;
grant execute on function public.has_coadmin_perm(text) to public, anon, authenticated, service_role;
