-- ============================================================================
-- Migration 010: Permanent Member Deletion + Automatic Sequential Renumbering
-- Deletes a member permanently (cascading attendance/chat/consents) and
-- renumbers all remaining members cleanly (1, 2, 3, ...) without unique-key
-- conflicts, syncing attendance.member_number and resetting member_number_seq.
-- ============================================================================

create or replace function public.delete_member_and_renumber(
  p_member_id uuid,
  p_actor_uid uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_member record;
  v_max_num integer := 0;
  v_actor uuid;
begin
  if current_setting('role', true) <> 'service_role'
     and public.current_user_role() is distinct from 'main_admin' then
    raise exception 'Forbidden: Main Admin only';
  end if;

  select id, uid, member_number, full_name, mobile_number
  into v_member
  from public.members
  where id = p_member_id
  for update;

  if not found then
    raise exception 'Member not found';
  end if;

  -- Delete member row (cascades attendance, chat, consents, birthday alerts)
  delete from public.members where id = p_member_id;

  -- Two-step collision-free renumbering (1, 2, 3, ...)
  update public.members
  set member_number = member_number + 1000000
  where id is not null;

  with ordered as (
    select id, row_number() over (order by member_number asc, created_at asc) as new_num
    from public.members
  )
  update public.members m
  set member_number = o.new_num
  from ordered o
  where m.id = o.id;

  -- Keep attendance.member_number synchronized with renumbered members
  update public.attendance a
  set member_number = m.member_number
  from public.members m
  where a.member_id = m.id
    and a.member_number is distinct from m.member_number;

  select coalesce(max(member_number), 0)
  into v_max_num
  from public.members;

  if v_max_num = 0 then
    perform pg_catalog.setval('public.member_number_seq', 1, false);
  else
    perform pg_catalog.setval('public.member_number_seq', v_max_num, true);
  end if;

  v_actor := coalesce(p_actor_uid, auth.uid());
  if v_actor is not null then
    insert into public.activity_logs (
      actor_uid,
      actor_role,
      action,
      target_collection,
      target_id,
      old_value,
      new_value
    )
    values (
      v_actor,
      'main_admin',
      'member_deleted_permanently',
      'members',
      p_member_id,
      jsonb_build_object(
        'memberNumber', v_member.member_number,
        'fullName', v_member.full_name,
        'mobileNumber', v_member.mobile_number
      ),
      jsonb_build_object('remainingCount', v_max_num)
    );
  end if;

  return jsonb_build_object(
    'deleted_uid', v_member.uid,
    'remaining_count', v_max_num
  );
end;
$$;

revoke all on function public.delete_member_and_renumber(uuid, uuid) from public, anon, authenticated;
grant execute on function public.delete_member_and_renumber(uuid, uuid) to service_role;
