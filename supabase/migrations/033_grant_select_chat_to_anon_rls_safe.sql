-- 033_grant_select_chat_to_anon_rls_safe.sql
-- Fixes: PostgrestException(message: permission denied for table chat_conversations, code: 42501)
-- RLS policies on chat_conversations and chat_messages already restrict all rows
-- `TO authenticated` (using current_user_role() / current_user_member_id()).
-- Granting table-level SELECT to `anon` ensures transient token-refresh or
-- realtime reconnect requests return 0 rows instead of throwing 42501.

grant select on public.chat_conversations to anon, authenticated;
grant select on public.chat_messages to anon, authenticated;
