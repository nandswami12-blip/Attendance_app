-- 039_member_whatsapp_consent_rls.sql
-- Allows signed-in Members to view, grant, and withdraw their own
-- WhatsApp Opt-in consent in `public.whatsapp_consent`.

alter table if exists public.whatsapp_consent enable row level security;

grant select, insert, update on public.whatsapp_consent to authenticated;

drop policy if exists whatsapp_consent_select on public.whatsapp_consent;
create policy whatsapp_consent_select on public.whatsapp_consent
for select
to authenticated
using (
  public.current_user_role() in ('main_admin', 'co_admin')
  or member_id = public.current_user_member_id()
);

drop policy if exists whatsapp_consent_insert on public.whatsapp_consent;
create policy whatsapp_consent_insert on public.whatsapp_consent
for insert
to authenticated
with check (
  public.current_user_role() in ('main_admin', 'co_admin')
  or member_id = public.current_user_member_id()
);

drop policy if exists whatsapp_consent_update on public.whatsapp_consent;
create policy whatsapp_consent_update on public.whatsapp_consent
for update
to authenticated
using (
  public.current_user_role() in ('main_admin', 'co_admin')
  or member_id = public.current_user_member_id()
)
with check (
  public.current_user_role() in ('main_admin', 'co_admin')
  or member_id = public.current_user_member_id()
);
