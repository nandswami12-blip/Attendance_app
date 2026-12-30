import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;

    const authHeader = req.headers.get('Authorization') ?? '';
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(supabaseUrl, serviceKey);

    const { data: { user: actor } } = await userClient.auth.getUser();
    if (!actor) {
      return json({ error: 'Unauthenticated' }, 401);
    }

    const { data: actorRow, error: actorErr } = await userClient
      .from('users')
      .select('role, status, vibhag')
      .eq('id', actor.id)
      .maybeSingle();

    if (actorErr) {
      return json({ error: `User lookup failed: ${actorErr.message}` }, 403);
    }
    if (!actorRow) {
      return json({ error: `No profile row in public.users for ${actor.id}` }, 403);
    }
    if (String(actorRow.status).toLowerCase() !== 'active') {
      return json({ error: 'Account inactive' }, 403);
    }

    const body = await req.json();
    const action = body.action as string;

    if (action === 'createCoAdminUser') {
      if (actorRow.role !== 'main_admin') return json({ error: 'Main Admin only' }, 403);
      const { name, mobileNumber, email, password } = body;
      const cleanName = String(name ?? '').trim();
      const cleanMobile = normalizeMobile(mobileNumber);
      const cleanEmail = String(email ?? '').trim().toLowerCase() ||
        (cleanMobile.length >= 10 ? `${cleanMobile}@loyadham.app` : '');
      const rawPass = String(password ?? '').trim();
      const finalPassword = rawPass.length >= 6
        ? rawPass
        : (cleanMobile.length >= 6 ? cleanMobile.slice(-6) : 'Mandal@123');
      const vibhag = String(body.vibhag ?? 'A').toUpperCase() === 'B' ? 'B' : 'A';

      if (!cleanName || cleanMobile.length < 10 || !cleanEmail.includes('@')) {
        return json({ error: 'Valid name, 10-digit mobile number, and email are required' }, 400);
      }

      // Check if this member/user already exists so we promote/sync cleanly instead of failing
      const { data: existingMember } = await adminClient
        .from('members')
        .select('id, uid, status')
        .or(`mobile_number.eq.${cleanMobile},email.eq.${cleanEmail}`)
        .maybeSingle();

      const { data: existingUser } = await adminClient
        .from('users')
        .select('id, role, member_id')
        .or(`mobile_number.eq.${cleanMobile},email.eq.${cleanEmail}`)
        .maybeSingle();

      if (existingUser?.role === 'main_admin') {
        return json({ error: 'Cannot modify Main Admin via Co-Admin form' }, 400);
      }

      let uid: string | null = existingMember?.uid ?? existingUser?.id ?? null;

      if (uid) {
        const { error: updErr } = await adminClient.auth.admin.updateUserById(uid, {
          email: cleanEmail,
          password: finalPassword,
          email_confirm: true,
          user_metadata: { name: cleanName },
        });
        if (updErr) return json({ error: updErr.message }, 400);
      } else {
        const { data: created, error } = await adminClient.auth.admin.createUser({
          email: cleanEmail,
          password: finalPassword,
          email_confirm: true,
          user_metadata: { name: cleanName },
        });
        if (error) return json({ error: error.message }, 400);
        uid = created.user.id;
      }

      let memberId: string | null = existingMember?.id ?? existingUser?.member_id ?? null;
      if (memberId) {
        const { error: mUpdErr } = await adminClient
          .from('members')
          .update({
            uid,
            full_name: cleanName,
            mobile_number: cleanMobile,
            email: cleanEmail,
            vibhag,
            status: 'active',
            updated_at: new Date().toISOString(),
          })
          .eq('id', memberId);
        if (mUpdErr) return json({ error: mUpdErr.message }, 400);
      } else {
        const { data: newMember, error: mInsErr } = await adminClient
          .from('members')
          .insert({
            uid,
            full_name: cleanName,
            mobile_number: cleanMobile,
            email: cleanEmail,
            notes: 'Co-Admin',
            vibhag,
            status: 'active',
            created_by: actor.id,
          })
          .select('id')
          .single();
        if (mInsErr) return json({ error: mInsErr.message }, 400);
        memberId = newMember?.id ?? null;
      }

      const { error: uErr } = await adminClient.from('users').upsert({
        id: uid,
        role: 'co_admin',
        member_id: memberId,
        name: cleanName,
        mobile_number: cleanMobile,
        email: cleanEmail,
        vibhag,
        status: 'active',
        updated_at: new Date().toISOString(),
      }, { onConflict: 'id' });
      if (uErr) return json({ error: uErr.message }, 400);

      const { error: pErr } = await adminClient
        .from('roles_permissions')
        .upsert({ user_id: uid }, { onConflict: 'user_id' });
      if (pErr) return json({ error: pErr.message }, 400);

      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'co_admin_created',
        target_collection: 'users',
        target_id: uid,
        new_value: { name: cleanName, email: cleanEmail, mobile: cleanMobile, memberId },
      });
      return json({ uid, memberId, email: cleanEmail, mobileNumber: cleanMobile });
    }

    if (action === 'updateCoAdminPermissions') {
      if (actorRow.role !== 'main_admin') return json({ error: 'Main Admin only' }, 403);
      const { coAdminUid, permissions } = body;
      const { data: oldPerms } = await adminClient
        .from('roles_permissions')
        .select()
        .eq('user_id', coAdminUid)
        .maybeSingle();

      await adminClient.from('roles_permissions').upsert({
        user_id: coAdminUid,
        ...permissions,
      });
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'co_admin_permissions_updated',
        target_collection: 'roles_permissions',
        target_id: coAdminUid,
        old_value: oldPerms,
        new_value: permissions,
      });
      return json({ success: true });
    }

    if (action === 'toggleCoAdminStatus') {
      if (actorRow.role !== 'main_admin') return json({ error: 'Main Admin only' }, 403);
      const { coAdminUid, status } = body;
      const nextStatus = status === 'inactive' ? 'inactive' : 'active';
      const { data: existing } = await adminClient
        .from('users')
        .select('status, member_id')
        .eq('id', coAdminUid)
        .single();
      await adminClient
        .from('users')
        .update({ status: nextStatus, updated_at: new Date().toISOString() })
        .eq('id', coAdminUid);
      if (existing?.member_id) {
        await adminClient
          .from('members')
          .update({ status: nextStatus, updated_at: new Date().toISOString() })
          .eq('id', existing.member_id);
      }
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: nextStatus === 'active' ? 'co_admin_activated' : 'co_admin_deactivated',
        target_collection: 'users',
        target_id: coAdminUid,
        old_value: { status: existing?.status },
        new_value: { status: nextStatus },
      });
      return json({ success: true });
    }

    if (action === 'demoteCoAdminToMember') {
      if (actorRow.role !== 'main_admin') return json({ error: 'Main Admin only' }, 403);
      const { coAdminUid } = body;
      if (!coAdminUid) return json({ error: 'coAdminUid is required' }, 400);
      await adminClient
        .from('users')
        .update({
          role: 'member',
          permissions: {},
          updated_at: new Date().toISOString(),
        })
        .eq('id', coAdminUid);
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'co_admin_demoted_to_member',
        target_collection: 'users',
        target_id: coAdminUid,
        old_value: { role: 'co_admin' },
        new_value: { role: 'member' },
      });
      return json({ success: true });
    }

    if (action === 'createMemberAccount') {
      const allowed = await hasPerm(adminClient, actor.id, actorRow.role, 'can_add_member');
      if (!allowed) return json({ error: 'Permission denied' }, 403);
      const result = await createSingleMember(adminClient, actor.id, actorRow.role, body);
      return json(result);
    }

    if (action === 'importMembersBatch') {
      const allowed = await hasPerm(adminClient, actor.id, actorRow.role, 'can_add_member');
      if (!allowed) return json({ error: 'Permission denied' }, 403);
      const rows = (body.rows ?? []) as Array<Record<string, string>>;
      const defaultPassword = String(body.defaultPassword ?? '');
      let importedCount = 0;
      const errors: string[] = [];
      for (const r of rows) {
        try {
          const digits = String(r.mobileNumber ?? '').replace(/[^0-9]/g, '');
          const rowPass = (!defaultPassword || defaultPassword === 'AUTO_MOBILE_LAST6')
            ? (digits.length >= 6 ? digits.slice(-6) : 'Mandal@123')
            : defaultPassword;
          await createSingleMember(adminClient, actor.id, actorRow.role, {
            fullName: r.fullName,
            mobileNumber: r.mobileNumber,
            email: r.email,
            initialPassword: rowPass,
            notes: r.notes ?? '',
            address: r.address ?? '',
            dateOfBirth: r.dateOfBirth ?? '',
            photoUrl: r.photoUrl ?? '',
            vibhag: actorRow.role === 'co_admin' ? (actorRow.vibhag ?? 'A') : (r.vibhag ?? body.vibhag ?? 'A'),
          });
          importedCount++;
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          errors.push(`${r.fullName ?? r.mobileNumber ?? 'Row'}: ${msg}`);
        }
      }
      return json({ importedCount, errors });
    }

    if (action === 'syncMembersFromExcel') {
      const canAdd = await hasPerm(adminClient, actor.id, actorRow.role, 'can_add_member');
      const canEdit = await hasPerm(adminClient, actor.id, actorRow.role, 'can_edit_member');
      if (!canAdd && !canEdit) return json({ error: 'Permission denied' }, 403);

      const rows = (body.rows ?? []) as Array<Record<string, string>>;
      let updatedCount = 0;
      let notFoundCount = 0;
      const errors: string[] = [];

      for (const r of rows) {
        const mobileNumber = String(r.mobileNumber ?? '').replace(/[^0-9]/g, '');
        const fullName = String(r.fullName ?? '').trim();
        if (mobileNumber.length < 10 || !fullName) continue;

        try {
          const { data: existing } = await adminClient
            .from('members')
            .select('id, uid')
            .eq('mobile_number', mobileNumber)
            .maybeSingle();

          if (!existing) {
            notFoundCount++;
            continue;
          }

          const updatePayload: Record<string, unknown> = {
            full_name: fullName,
            updated_at: new Date().toISOString(),
          };
          if (r.notes !== undefined && String(r.notes).trim() !== '') {
            updatePayload.notes = String(r.notes).trim();
          }
          if (r.address !== undefined && String(r.address).trim() !== '') {
            updatePayload.address = String(r.address).trim();
          }
          if (r.dateOfBirth !== undefined && String(r.dateOfBirth).trim() !== '') {
            updatePayload.date_of_birth = String(r.dateOfBirth).trim();
          }
          let finalPhotoUrl = String(r.photoUrl ?? '').trim();
          if (finalPhotoUrl.includes('drive.google.com')) {
            const uploaded = await mirrorDrivePhotoToStorage(
              adminClient,
              existing.id,
              finalPhotoUrl,
            );
            if (uploaded.publicUrl) {
              finalPhotoUrl = uploaded.publicUrl;
            } else if (uploaded.error) {
              errors.push(`${fullName} (Photo): ${uploaded.error}`);
            }
          }
          if (finalPhotoUrl !== '') {
            updatePayload.photo_url = finalPhotoUrl;
          }

          const { error: updErr } = await adminClient
            .from('members')
            .update(updatePayload)
            .eq('id', existing.id);
          if (updErr) throw new Error(updErr.message);

          if (existing.uid) {
            await adminClient
              .from('users')
              .update({ name: fullName, updated_at: new Date().toISOString() })
              .eq('id', existing.uid);
          }

          await adminClient
            .from('attendance')
            .update({ member_name: fullName })
            .eq('member_id', existing.id);

          updatedCount++;
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          errors.push(`${fullName} (${mobileNumber}): ${msg}`);
        }
      }

      return json({ updatedCount, notFoundCount, errors });
    }

    if (action === 'updateMemberDetails') {
      const allowed = await hasPerm(adminClient, actor.id, actorRow.role, 'can_edit_member');
      if (!allowed) return json({ error: 'Permission denied' }, 403);
      const { memberId, fullName, mobileNumber, email, notes, address, dateOfBirth, gender, photoUrl } = body;
      const cleanMobile = normalizeMobile(mobileNumber);
      const cleanEmail = String(email ?? '').trim().toLowerCase();
      const { data: existing } = await adminClient.from('members').select().eq('id', memberId).single();
      const vibhag = actorRow.role === 'co_admin'
        ? (actorRow.vibhag ?? existing?.vibhag ?? 'A')
        : (String(body.vibhag ?? existing?.vibhag ?? 'A').toUpperCase() === 'B' ? 'B' : 'A');

      if (existing?.uid && cleanEmail && cleanEmail !== String(existing?.email ?? '').trim().toLowerCase()) {
        const { error: authUpdErr } = await adminClient.auth.admin.updateUserById(existing.uid, {
          email: cleanEmail,
          email_confirm: true,
        });
        if (authUpdErr) return json({ error: authUpdErr.message }, 400);
      }

      const { error: mUpdErr } = await adminClient.from('members').update({
        full_name: String(fullName ?? '').trim(),
        mobile_number: cleanMobile,
        email: cleanEmail,
        notes,
        address: address ?? '',
        date_of_birth: dateOfBirth ?? '',
        gender: gender ?? '',
        photo_url: photoUrl,
        vibhag,
        updated_at: new Date().toISOString(),
      }).eq('id', memberId);
      if (mUpdErr) return json({ error: mUpdErr.message }, 400);

      if (existing?.uid) {
        await adminClient.from('users').update({
          name: String(fullName ?? '').trim(),
          mobile_number: cleanMobile,
          email: cleanEmail || String(existing?.email ?? '').trim().toLowerCase(),
          vibhag,
          updated_at: new Date().toISOString(),
        }).eq('id', existing.uid);
      }
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: actorRow.role,
        action: 'member_updated',
        target_collection: 'members',
        target_id: memberId,
        old_value: existing,
        new_value: { fullName, mobileNumber, email },
      });
      return json({ success: true });
    }

    if (action === 'toggleMemberStatus') {
      const allowed = await hasPerm(adminClient, actor.id, actorRow.role, 'can_toggle_member_status');
      if (!allowed) return json({ error: 'Permission denied' }, 403);
      const { memberId, status } = body;
      const { data: existing } = await adminClient.from('members').select('uid, status').eq('id', memberId).single();
      await adminClient.from('members').update({ status, updated_at: new Date().toISOString() }).eq('id', memberId);
      if (existing?.uid) {
        await adminClient.from('users').update({ status, updated_at: new Date().toISOString() }).eq('id', existing.uid);
      }
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: actorRow.role,
        action: status === 'active' ? 'member_activated' : 'member_deactivated',
        target_collection: 'members',
        target_id: memberId,
        old_value: { status: existing?.status },
        new_value: { status },
      });
      return json({ success: true });
    }

    if (action === 'deleteMemberPermanently') {
      if (actorRow.role !== 'main_admin') {
        return json({ error: 'Main Admin only' }, 403);
      }
      const { memberId } = body;
      if (!memberId) {
        return json({ error: 'memberId required' }, 400);
      }

      const { data: result, error: delErr } = await adminClient.rpc(
        'delete_member_and_renumber',
        {
          p_member_id: memberId,
          p_actor_uid: actor.id,
        },
      );
      if (delErr) {
        return json({ error: delErr.message }, 400);
      }

      const deletedUid = (result as { deleted_uid?: string } | null)?.deleted_uid;
      if (deletedUid) {
        await adminClient.auth.admin.deleteUser(deletedUid);
      }

      return json({
        success: true,
        remainingCount: (result as { remaining_count?: number } | null)?.remaining_count ?? 0,
      });
    }

    if (action === 'promoteMemberToCoAdmin') {
      if (actorRow.role !== 'main_admin') {
        return json({ error: 'Main Admin only' }, 403);
      }
      const { memberId } = body;
      if (!memberId) {
        return json({ error: 'memberId required' }, 400);
      }

      const { data: memberRow, error: mErr } = await adminClient
        .from('members')
        .select('id, uid, full_name, mobile_number, email, vibhag, status')
        .eq('id', memberId)
        .maybeSingle();

      if (mErr || !memberRow) {
        return json({ error: 'Member not found' }, 404);
      }
      if (!memberRow.uid) {
        return json({ error: 'Member has no linked login account' }, 400);
      }

      const { error: uErr } = await adminClient
        .from('users')
        .upsert({
          id: memberRow.uid,
          role: 'co_admin',
          member_id: memberRow.id,
          name: memberRow.full_name,
          mobile_number: memberRow.mobile_number,
          email: memberRow.email,
          vibhag: memberRow.vibhag ?? 'A',
          status: memberRow.status === 'inactive' ? 'inactive' : 'active',
          updated_at: new Date().toISOString(),
        }, { onConflict: 'id' });

      if (uErr) {
        return json({ error: uErr.message }, 400);
      }

      await adminClient
        .from('roles_permissions')
        .upsert({ user_id: memberRow.uid }, { onConflict: 'user_id' });

      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'member_promoted_to_coadmin',
        target_collection: 'users',
        target_id: memberRow.uid,
        new_value: {
          memberId: memberRow.id,
          fullName: memberRow.full_name,
          vibhag: memberRow.vibhag ?? 'A',
        },
      });

      return json({
        success: true,
        uid: memberRow.uid,
        memberId: memberRow.id,
      });
    }

    if (action === 'setUserTempPassword') {
      if (actorRow.role !== 'main_admin') {
        return json({ error: 'Main Admin only' }, 403);
      }
      const { userId, newPassword } = body;
      const passStr = String(newPassword ?? '').trim();
      if (!userId) return json({ error: 'userId required' }, 400);
      if (passStr.length < 6) {
        return json({ error: 'Password must be at least 6 characters' }, 400);
      }

      const { data: targetUser, error: uErr } = await adminClient
        .from('users')
        .select('id, role, member_id, name, mobile_number, email, vibhag, status')
        .eq('id', userId)
        .maybeSingle();

      if (uErr || !targetUser) {
        return json({ error: 'User account not found' }, 404);
      }
      if (targetUser.role === 'main_admin' && targetUser.id !== actor.id) {
        return json({ error: 'Cannot reset another Main Admin password' }, 403);
      }

      const { data: updData, error: updErr } = await adminClient.auth.admin.updateUserById(
        targetUser.id,
        { password: passStr, email_confirm: true },
      );
      if (updErr) {
        return json({ error: updErr.message }, 400);
      }

      const authEmail = String(updData?.user?.email ?? targetUser.email ?? '').trim().toLowerCase();
      const cleanMobile = normalizeMobile(targetUser.mobile_number);
      await adminClient.from('users').update({
        email: authEmail,
        mobile_number: cleanMobile || targetUser.mobile_number,
        updated_at: new Date().toISOString(),
      }).eq('id', targetUser.id);
      if (targetUser.role === 'co_admin') {
        await adminClient
          .from('roles_permissions')
          .upsert({ user_id: targetUser.id }, { onConflict: 'user_id' });
      }

      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'user_temp_password_set',
        target_collection: 'users',
        target_id: targetUser.id,
        new_value: { name: targetUser.name, role: targetUser.role },
      });

      return json({ success: true });
    }

    if (action === 'setMemberTempPassword') {
      if (actorRow.role !== 'main_admin') {
        return json({ error: 'Main Admin only' }, 403);
      }
      const { memberId, newPassword } = body;
      const passStr = String(newPassword ?? '').trim();
      if (!memberId) return json({ error: 'memberId required' }, 400);
      if (passStr.length < 6) {
        return json({ error: 'Password must be at least 6 characters' }, 400);
      }

      const { data: memberRow, error: mErr } = await adminClient
        .from('members')
        .select('id, uid, full_name, mobile_number, email, vibhag, status')
        .eq('id', memberId)
        .maybeSingle();

      if (mErr || !memberRow) {
        return json({ error: 'Member not found' }, 404);
      }
      if (!memberRow.uid) {
        return json({ error: 'Member has no linked login account' }, 400);
      }

      const { data: updData, error: updErr } = await adminClient.auth.admin.updateUserById(
        memberRow.uid,
        { password: passStr, email_confirm: true },
      );
      if (updErr) {
        return json({ error: updErr.message }, 400);
      }

      const authEmail = String(updData?.user?.email ?? memberRow.email ?? '').trim().toLowerCase();
      const { data: existingUser } = await adminClient
        .from('users')
        .select('id, role')
        .eq('id', memberRow.uid)
        .maybeSingle();

      await adminClient.from('users').upsert({
        id: memberRow.uid,
        role: existingUser?.role ?? 'member',
        member_id: memberRow.id,
        name: memberRow.full_name,
        mobile_number: memberRow.mobile_number,
        email: authEmail,
        vibhag: memberRow.vibhag ?? 'A',
        status: memberRow.status === 'inactive' ? 'inactive' : 'active',
        updated_at: new Date().toISOString(),
      }, { onConflict: 'id' });

      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'member_temp_password_set',
        target_collection: 'members',
        target_id: memberRow.id,
        new_value: { fullName: memberRow.full_name },
      });

      return json({ success: true });
    }

    if (action === 'resetAllMembersPasswordToMobileLast6') {
      if (actorRow.role !== 'main_admin') {
        return json({ error: 'Main Admin only' }, 403);
      }

      const { data: activeMembers, error: listErr } = await adminClient
        .from('members')
        .select('id, uid, full_name, mobile_number, email, vibhag, status')
        .eq('status', 'active');

      if (listErr) {
        return json({ error: listErr.message }, 400);
      }

      let updatedCount = 0;
      let skippedCount = 0;
      const errors: string[] = [];

      for (const m of (activeMembers ?? [])) {
        if (!m.uid || m.uid === actor.id) {
          skippedCount++;
          continue;
        }
        const digits = String(m.mobile_number ?? '').replace(/[^0-9]/g, '');
        if (digits.length < 6) {
          skippedCount++;
          continue;
        }
        const last6 = digits.slice(-6);
        try {
          const { data: existingUser } = await adminClient
            .from('users')
            .select('role')
            .eq('id', m.uid)
            .maybeSingle();
          if (existingUser?.role === 'main_admin') {
            skippedCount++;
            continue;
          }

          const { data: updData, error: updErr } = await adminClient.auth.admin.updateUserById(
            m.uid,
            { password: last6, email_confirm: true },
          );
          if (updErr) throw new Error(updErr.message);

          const authEmail = String(updData?.user?.email ?? m.email ?? '').trim().toLowerCase();
          await adminClient.from('users').upsert({
            id: m.uid,
            role: existingUser?.role ?? 'member',
            member_id: m.id,
            name: m.full_name,
            mobile_number: digits,
            email: authEmail,
            vibhag: m.vibhag ?? 'A',
            status: 'active',
            updated_at: new Date().toISOString(),
          }, { onConflict: 'id' });

          updatedCount++;
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          errors.push(`${m.full_name ?? digits}: ${msg}`);
        }
      }

      return json({ updatedCount, skippedCount, errors });
    }

    return json({ error: 'Unknown action' }, 400);
  } catch (err) {
    return json({ error: String(err) }, 500);
  }
});

async function hasPerm(client: any, uid: string, role: string, col: string): Promise<boolean> {
  if (role === 'main_admin') return true;
  if (role !== 'co_admin') return false;
  const { data } = await client.from('roles_permissions').select(col).eq('user_id', uid).maybeSingle();
  return Boolean(data?.[col]);
}

function normalizeMobile(raw: unknown): string {
  const digits = String(raw ?? '').replace(/[^0-9]/g, '');
  if (digits.length >= 10) return digits.slice(-10);
  return digits;
}

async function createSingleMember(client: any, actorId: string, actorRole: string, body: any) {
  const fullName = String(body.fullName ?? '').trim();
  const mobileNumber = normalizeMobile(body.mobileNumber);
  const rawEmail = String(body.email ?? '').trim().toLowerCase();
  const email = rawEmail || (mobileNumber.length >= 10 ? `${mobileNumber}@loyadham.app` : '');
  const rawPass = String(body.initialPassword ?? '').trim();
  const password = rawPass.length >= 6
    ? rawPass
    : (mobileNumber.length >= 6 ? mobileNumber.slice(-6) : 'Mandal@123');
  const notes = String(body.notes ?? '').trim();
  const address = String(body.address ?? '').trim();
  const dateOfBirth = String(body.dateOfBirth ?? '').trim();
  const gender = String(body.gender ?? '').trim();
  const photoUrl = String(body.photoUrl ?? '').trim();
  const vibhag = String(body.vibhag ?? 'A').toUpperCase() === 'B' ? 'B' : 'A';

  if (!fullName || mobileNumber.length < 10 || !email.includes('@')) {
    throw new Error('Valid name, 10-digit mobile number, and email are required');
  }

  const { data: created, error } = await client.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { name: fullName },
  });
  if (error) throw new Error(error.message);

  const { data: memberRow, error: memberErr } = await client
    .from('members')
    .insert({
      uid: created.user.id,
      full_name: fullName,
      mobile_number: mobileNumber,
      email,
      notes,
      address,
      date_of_birth: dateOfBirth,
      gender,
      photo_url: photoUrl,
      vibhag,
      status: 'active',
      created_by: actorId,
    })
    .select()
    .single();
  if (memberErr) {
    await client.auth.admin.deleteUser(created.user.id);
    throw new Error(memberErr.message);
  }

  if (photoUrl.includes('drive.google.com')) {
    const mirrored = await mirrorDrivePhotoToStorage(client, memberRow.id, photoUrl);
    if (mirrored.publicUrl) {
      await client
        .from('members')
        .update({ photo_url: mirrored.publicUrl })
        .eq('id', memberRow.id);
    }
  }

  const { error: userErr } = await client.from('users').upsert({
    id: created.user.id,
    role: 'member',
    member_id: memberRow.id,
    name: fullName,
    mobile_number: mobileNumber,
    email,
    vibhag,
    status: 'active',
  }, { onConflict: 'id' });
  if (userErr) {
    await client.from('members').delete().eq('id', memberRow.id);
    await client.auth.admin.deleteUser(created.user.id);
    throw new Error(userErr.message);
  }

  await client.from('activity_logs').insert({
    actor_uid: actorId,
    actor_role: actorRole,
    action: 'member_added',
    target_collection: 'members',
    target_id: memberRow.id,
    new_value: { memberNumber: memberRow.member_number, fullName, mobileNumber },
  });

  return { memberId: memberRow.id, memberNumber: memberRow.member_number };
}

async function mirrorDrivePhotoToStorage(
  client: any,
  memberId: string,
  driveUrl: string,
): Promise<{ publicUrl?: string; error?: string }> {
  const match = driveUrl.match(
    /drive\.google\.com\/(?:open\?id=|uc\?[^#]*\bid=|file\/d\/|thumbnail\?id=)([A-Za-z0-9_-]+)/,
  );
  if (!match) return {};
  const fileId = match[1];
  const candidates = [
    `https://drive.google.com/thumbnail?id=${fileId}&sz=w600`,
    `https://drive.google.com/uc?export=download&id=${fileId}`,
  ];

  for (const url of candidates) {
    try {
      const resp = await fetch(url, { redirect: 'follow' });
      const ct = (resp.headers.get('content-type') ?? '').toLowerCase();
      if (resp.ok && ct.startsWith('image/')) {
        const bytes = new Uint8Array(await resp.arrayBuffer());
        const path = `${memberId}/profile.jpg`;
        const { error: upErr } = await client.storage
          .from('member-photos')
          .upload(path, bytes, { contentType: ct, upsert: true });
        if (upErr) {
          return { error: upErr.message };
        }
        const { data } = client.storage.from('member-photos').getPublicUrl(path);
        return { publicUrl: data.publicUrl };
      }
    } catch {
      // Try next candidate
    }
  }
  return {
    error: 'Google Drive photo is private (share folder as Anyone with the link -> Viewer)',
  };
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}
