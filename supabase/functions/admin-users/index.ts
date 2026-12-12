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
      .select('role, status')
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
      const { data: created, error } = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { name },
      });
      if (error) return json({ error: error.message }, 400);

      await adminClient.from('users').insert({
        id: created.user.id,
        role: 'co_admin',
        name,
        mobile_number: String(mobileNumber).replace(/[^0-9]/g, ''),
        email: email.toLowerCase(),
        status: 'active',
      });
      await adminClient.from('roles_permissions').insert({ user_id: created.user.id });
      await adminClient.from('activity_logs').insert({
        actor_uid: actor.id,
        actor_role: 'main_admin',
        action: 'co_admin_created',
        target_collection: 'users',
        target_id: created.user.id,
        new_value: { name, email },
      });
      return json({ uid: created.user.id });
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
        .select('status')
        .eq('id', coAdminUid)
        .single();
      await adminClient
        .from('users')
        .update({ status: nextStatus, updated_at: new Date().toISOString() })
        .eq('id', coAdminUid);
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
      for (const r of rows) {
        try {
          await createSingleMember(adminClient, actor.id, actorRow.role, {
            fullName: r.fullName,
            mobileNumber: r.mobileNumber,
            email: r.email,
            initialPassword: defaultPassword,
            notes: r.notes ?? '',
          });
          importedCount++;
        } catch {
          // Skip duplicates/invalid rows safely
        }
      }
      return json({ importedCount });
    }

    if (action === 'updateMemberDetails') {
      const allowed = await hasPerm(adminClient, actor.id, actorRow.role, 'can_edit_member');
      if (!allowed) return json({ error: 'Permission denied' }, 403);
      const { memberId, fullName, mobileNumber, email, notes, address, dateOfBirth, gender, photoUrl } = body;
      const { data: existing } = await adminClient.from('members').select().eq('id', memberId).single();
      await adminClient.from('members').update({
        full_name: fullName,
        mobile_number: mobileNumber,
        email,
        notes,
        address: address ?? '',
        date_of_birth: dateOfBirth ?? '',
        gender: gender ?? '',
        photo_url: photoUrl,
        updated_at: new Date().toISOString(),
      }).eq('id', memberId);
      if (existing?.uid) {
        await adminClient.from('users').update({
          name: fullName,
          mobile_number: mobileNumber,
          email,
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

async function createSingleMember(client: any, actorId: string, actorRole: string, body: any) {
  const fullName = String(body.fullName ?? '').trim();
  const mobileNumber = String(body.mobileNumber ?? '').replace(/[^0-9]/g, '');
  const email = String(body.email ?? '').trim().toLowerCase();
  const password = String(body.initialPassword ?? '');
  const notes = String(body.notes ?? '').trim();
  const address = String(body.address ?? '').trim();
  const dateOfBirth = String(body.dateOfBirth ?? '').trim();
  const gender = String(body.gender ?? '').trim();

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
      status: 'active',
      created_by: actorId,
    })
    .select()
    .single();
  if (memberErr) {
    await client.auth.admin.deleteUser(created.user.id);
    throw new Error(memberErr.message);
  }

  await client.from('users').insert({
    id: created.user.id,
    role: 'member',
    member_id: memberRow.id,
    name: fullName,
    mobile_number: mobileNumber,
    email,
    status: 'active',
  });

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

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}
