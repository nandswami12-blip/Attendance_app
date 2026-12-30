-- ============================================================================
-- Migration 007: Include Co-Admins in Unified Attendance (Link to public.members)
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive migration:
-- - Links every existing co_admin in public.users to a public.members row
--   (matching by mobile_number/email or creating one) so Co-Admins appear
--   in Take Attendance together with all other active members.
-- - Allows any user with a linked member_id (member or co_admin) to read
--   their own attendance and own member record.
-- ============================================================================

do $$
declare
  v_user record;
  v_member_id uuid;
  v_clean_mobile text;
begin
  for v_user in
    select id, name, mobile_number, email, status
    from public.users
    where role = 'co_admin'
      and member_id is null
  loop
    v_member_id := null;
    v_clean_mobile := regexp_replace(coalesce(v_user.mobile_number, ''), '[^0-9]', '', 'g');

    -- Try matching existing member by mobile_number or email
    select m.id into v_member_id
    from public.members m
    where (v_clean_mobile <> '' and m.mobile_number = v_clean_mobile)
       or (coalesce(v_user.email, '') <> '' and lower(m.email) = lower(v_user.email))
    limit 1;

    if v_member_id is null then
      insert into public.members (
        uid,
        full_name,
        mobile_number,
        email,
        notes,
        status
      )
      values (
        v_user.id,
        coalesce(nullif(trim(v_user.name), ''), 'Co-Admin'),
        case when v_clean_mobile <> '' then v_clean_mobile else substr(v_user.id::text, 1, 10) end,
        lower(coalesce(nullif(trim(v_user.email), ''), v_user.id::text || '@loyadham.app')),
        'Co-Admin',
        case when lower(coalesce(v_user.status, 'active')) = 'inactive' then 'inactive' else 'active' end
      )
      returning id into v_member_id;
    else
      update public.members
      set uid = coalesce(uid, v_user.id),
          updated_at = pg_catalog.now()
      where id = v_member_id;
    end if;

    update public.users
    set member_id = v_member_id,
        updated_at = pg_catalog.now()
    where id = v_user.id;
  end loop;
end;
$$;

-- Allow any signed-in user with a linked member_id (Member or Co-Admin) to read their own attendance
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
    public.current_user_member_id() is not null
    and member_id = public.current_user_member_id()
  )
);
