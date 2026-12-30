-- 040_grant_execute_all_public_rpcs.sql
-- Fixes `42501 permission denied for function get_or_create_member_conversation`
-- (and prevents any RPC 42501 errors during token refresh).
-- All these SECURITY DEFINER functions enforce auth.uid() / current_user_role()
-- internally, so granting EXECUTE never bypasses authorization.

grant execute on function public.get_or_create_member_conversation(uuid, text) to anon, authenticated, service_role;
grant execute on function public.get_vibhag_coadmins() to anon, authenticated, service_role;
grant execute on function public.send_private_chat_message(uuid, text, text, text, text, text) to anon, authenticated, service_role;
grant execute on function public.mark_conversation_read(uuid) to anon, authenticated, service_role;
grant execute on function public.mark_messages_delivered(uuid) to anon, authenticated, service_role;
grant execute on function public.mark_member_logged_out() to anon, authenticated, service_role;
grant execute on function public.mark_member_app_installed(text) to anon, authenticated, service_role;
