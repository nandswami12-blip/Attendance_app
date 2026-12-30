-- ============================================================================
-- Migration 003: Attendance Performance Indexes & Co-Admin Read RLS Hardening
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive migration only. Preserves all existing attendance data and rules.
-- ============================================================================

-- 1. Performance Indexes for 200+ Members & Growing Event History
create index if not exists idx_attendance_member_event_date
  on public.attendance (member_id, event_date desc);

create index if not exists idx_attendance_event_date
  on public.attendance (event_date desc, event_id);

create index if not exists idx_members_status_number
  on public.members (status, member_number asc);

-- 2. Tighten Co-Admin Read RLS on public.attendance
-- Co-Admins can read attendance ONLY when granted can_take_attendance,
-- can_view_reports, or can_prepare_reminders (for absent reminders).
-- Members can read ONLY their own records; Main Admin retains full access.
drop policy if exists "attendance_read" on public.attendance;
create policy "attendance_read" on public.attendance
for select using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_take_attendance')
      or public.has_coadmin_perm('can_view_reports')
      or public.has_coadmin_perm('can_prepare_reminders')
    )
  )
  or (
    public.current_user_role() = 'member'
    and member_id = public.current_user_member_id()
  )
);
