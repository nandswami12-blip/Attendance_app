import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function getFcmAccessToken(
  clientEmail: string,
  privateKeyPem: string,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: clientEmail,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${claim}`;

  const pemBody = privateKeyPem
    .replace(/\\n/g, '\n')
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const keyBytes = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));

  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    keyBytes.buffer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${base64UrlEncode(new Uint8Array(sigBuf))}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });
  const tokenJson = await tokenRes.json();
  if (!tokenRes.ok || !tokenJson.access_token) {
    throw new Error(`FCM OAuth error: ${JSON.stringify(tokenJson)}`);
  }
  return String(tokenJson.access_token);
}

interface PushSendParams {
  adminClient: ReturnType<typeof createClient>;
  userIds: string[];
  title: string;
  body: string;
  channelId: string;
  tag: string;
  data: Record<string, string>;
  imageUrl?: string | null;
}

async function sendFcmToUsers({
  adminClient,
  userIds,
  title,
  body,
  channelId,
  tag,
  data,
  imageUrl,
}: PushSendParams): Promise<number> {
  const uniqueUserIds = Array.from(new Set(userIds.filter(Boolean)));
  if (uniqueUserIds.length === 0) return 0;

  const projectId = Deno.env.get('FCM_PROJECT_ID') ?? '';
  const clientEmail = Deno.env.get('FCM_CLIENT_EMAIL') ?? '';
  const privateKey = Deno.env.get('FCM_PRIVATE_KEY') ?? '';
  if (!projectId || !clientEmail || !privateKey) {
    return 0;
  }

  const { data: tokenRows, error: tokenErr } = await adminClient
    .from('user_push_tokens')
    .select('token, user_id')
    .in('user_id', uniqueUserIds)
    .eq('notifications_enabled', true);

  if (tokenErr || !tokenRows || tokenRows.length === 0) {
    return 0;
  }

  const tokenToUserId = new Map<string, string>();
  for (const r of tokenRows as Array<{ token: string; user_id: string }>) {
    if (r.token && r.user_id && !tokenToUserId.has(r.token)) {
      tokenToUserId.set(r.token, r.user_id);
    }
  }
  const tokens = Array.from(tokenToUserId.keys());
  if (tokens.length === 0) return 0;

  const accessToken = await getFcmAccessToken(clientEmail, privateKey);
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;
  const trimmedBody = body.length > 220 ? `${body.slice(0, 217)}...` : body;

  let sentCount = 0;
  const unregisteredUserIds = new Set<string>();
  await Promise.all(
    tokens.map(async (token) => {
      try {
        const res = await fetch(fcmUrl, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token,
              notification: {
                title,
                body: trimmedBody,
                ...(imageUrl ? { image: imageUrl } : {}),
              },
              android: {
                priority: 'high',
                notification: {
                  channel_id: channelId,
                  tag,
                  sound: 'default',
                  notification_priority: 'PRIORITY_MAX',
                  visibility: 'PUBLIC',
                  default_sound: true,
                  default_vibrate_timings: true,
                  ...(imageUrl ? { image: imageUrl } : {}),
                },
              },
              apns: {
                headers: { 'apns-priority': '10' },
                payload: {
                  aps: {
                    sound: 'default',
                  },
                },
              },
              data,
            },
          }),
        });
        if (res.ok) {
          sentCount++;
        } else if (res.status === 404 || res.status === 400) {
          const errBody = await res.text();
          if (errBody.includes('UNREGISTERED')) {
            await adminClient
              .from('user_push_tokens')
              .delete()
              .eq('token', token);
            const uid = tokenToUserId.get(token);
            if (uid) unregisteredUserIds.add(uid);
          }
        }
      } catch (err) {
        console.warn('[send-push-notification] token send error:', err);
      }
    }),
  );

  if (unregisteredUserIds.size > 0) {
    await Promise.all(
      Array.from(unregisteredUserIds).map(async (uid) => {
        try {
          const { count } = await adminClient
            .from('user_push_tokens')
            .select('token', { count: 'exact', head: true })
            .eq('user_id', uid);
          if ((count ?? 0) === 0) {
            const { data: userRow } = await adminClient
              .from('users')
              .select('member_id')
              .eq('id', uid)
              .maybeSingle();
            const memberId = (userRow as { member_id?: string | null } | null)?.member_id;
            if (memberId) {
              await adminClient
                .from('members')
                .update({ app_installed: false, app_platform: 'uninstalled' })
                .eq('id', memberId);
            }
          }
        } catch (err) {
          console.warn('[send-push-notification] app_installed reset error:', err);
        }
      }),
    );
  }

  return sentCount;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return json({ error: 'Method not allowed' }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const authHeader = req.headers.get('Authorization') ?? '';

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const {
      data: { user: actor },
    } = await userClient.auth.getUser();
    if (!actor) {
      return json({ error: 'Unauthenticated' }, 401);
    }

    const adminClient = createClient(supabaseUrl, serviceKey);
    const { data: actorRow, error: actorErr } = await adminClient
      .from('users')
      .select('id, role, status, vibhag')
      .eq('id', actor.id)
      .maybeSingle();

    if (actorErr || !actorRow || actorRow.status !== 'active') {
      return json({ error: 'Account inactive or not found' }, 403);
    }

    const bodyJson = (await req.json().catch(() => ({}))) as Record<
      string,
      unknown
    >;
    const kind = String(bodyJson['kind'] ?? '');

    if (kind === 'chat_message') {
      const messageId = String(bodyJson['message_id'] ?? '').trim();
      if (!messageId) {
        return json({ error: 'message_id required' }, 400);
      }

      const { data: msg, error: msgErr } = await adminClient
        .from('chat_messages')
        .select(
          'id, conversation_id, sender_user_id, sender_role, sender_name, message_text, message_type, attachment_url, attachment_type, attachment_name',
        )
        .eq('id', messageId)
        .maybeSingle();

      if (msgErr || !msg) {
        return json({ error: 'Message not found' }, 404);
      }
      if (msg.sender_user_id !== actor.id) {
        return json({ error: 'Forbidden' }, 403);
      }

      const { data: conv } = await adminClient
        .from('chat_conversations')
        .select('id, member_id')
        .eq('id', msg.conversation_id)
        .maybeSingle();
      if (!conv) {
        return json({ error: 'Conversation not found' }, 404);
      }

      const { data: member } = await adminClient
        .from('members')
        .select('id, full_name, member_number, vibhag')
        .eq('id', conv.member_id)
        .maybeSingle();

      let targetUserIds: string[] = [];
      let title = 'નંદ કિશોર મંડળ — સંદેશ';
      let route = '/my-chat';
      let convTitle = '';
      let convSubtitle = '';

      if (msg.sender_role === 'member') {
        const memberName = member?.full_name || msg.sender_name || 'Member';
        const memberVibhag = member?.vibhag || 'A';
        const numLabel = member?.member_number ? `#${member.member_number}` : '';
        title = `💬 ${memberName}${numLabel ? ` (${numLabel} • વિભાગ ${memberVibhag})` : ` (વિભાગ ${memberVibhag})`}`;
        route = `/chat/conversation/${msg.conversation_id}`;
        convTitle = memberName;
        convSubtitle = numLabel.isNotEmpty
            ? `${numLabel} • વિભાગ ${memberVibhag}`
            : `વિભાગ ${memberVibhag}`;

        const { data: mainAdmins } = await adminClient
          .from('users')
          .select('id')
          .eq('role', 'main_admin')
          .eq('status', 'active');

        const { data: coAdmins } = await adminClient
          .from('users')
          .select('id, vibhag')
          .eq('role', 'co_admin')
          .eq('status', 'active');

        const coAdminIds = (coAdmins ?? [])
          .filter(
            (u: { id: string; vibhag: string | null }) =>
              !u.vibhag || u.vibhag === memberVibhag,
          )
          .map((u: { id: string }) => u.id);

        let permittedCoIds: string[] = [];
        if (coAdminIds.length > 0) {
          const { data: perms } = await adminClient
            .from('roles_permissions')
            .select('user_id, can_view_member_chats, can_reply_to_member_chats')
            .in('user_id', coAdminIds);

          permittedCoIds = (perms ?? [])
            .filter(
              (p: {
                can_view_member_chats?: boolean;
                can_reply_to_member_chats?: boolean;
              }) => p.can_view_member_chats || p.can_reply_to_member_chats,
            )
            .map((p: { user_id: string }) => p.user_id);
        }

        targetUserIds = [
          ...(mainAdmins ?? []).map((u: { id: string }) => u.id),
          ...permittedCoIds,
        ].filter((id) => id !== actor.id);
      } else {
        title = `💬 ${msg.sender_name || 'નંદ કિશોર મંડળ'}`;
        route = '/my-chat';

        const { data: memberUsers } = await adminClient
          .from('users')
          .select('id')
          .eq('member_id', conv.member_id)
          .eq('status', 'active');

        targetUserIds = (memberUsers ?? [])
          .map((u: { id: string }) => u.id)
          .filter((id) => id !== actor.id);
      }

      const previewBody =
        msg.attachment_type === 'image' && msg.message_text === '📷 Photo'
          ? '📷 Photo'
          : msg.attachment_type === 'image'
            ? `📷 ${msg.message_text}`
            : msg.attachment_type === 'pdf'
              ? `📄 ${msg.attachment_name || msg.message_text}`
              : msg.message_text;

      const sent = await sendFcmToUsers({
        adminClient,
        userIds: targetUserIds,
        title,
        body: previewBody,
        channelId: 'mandal_chat_alerts_v3',
        tag: `chat_${msg.conversation_id}`,
        imageUrl: msg.attachment_type === 'image' ? msg.attachment_url : null,
        data: {
          type: 'chat_message',
          message_id: msg.id,
          conversation_id: msg.conversation_id,
          route,
          conv_title: convTitle,
          conv_subtitle: convSubtitle,
        },
      });

      return json({ ok: true, sent });
    }

    if (kind === 'broadcast') {
      const broadcastId = String(bodyJson['broadcast_id'] ?? '').trim();
      if (!broadcastId) {
        return json({ error: 'broadcast_id required' }, 400);
      }

      const { data: bc, error: bcErr } = await adminClient
        .from('chat_broadcasts')
        .select('id, sender_user_id, title, message_text')
        .eq('id', broadcastId)
        .maybeSingle();

      if (bcErr || !bc) {
        return json({ error: 'Broadcast not found' }, 404);
      }
      if (bc.sender_user_id !== actor.id) {
        return json({ error: 'Forbidden' }, 403);
      }

      const { data: msgRows } = await adminClient
        .from('chat_messages')
        .select('conversation_id, attachment_url, attachment_type, chat_conversations!inner(member_id)')
        .eq('broadcast_batch_id', broadcastId);

      const firstRow = (msgRows ?? [])[0] as
        | { attachment_url?: string | null; attachment_type?: string | null }
        | undefined;
      const bcImageUrl =
        firstRow?.attachment_type === 'image'
          ? (firstRow.attachment_url ?? null)
          : null;

      const memberIds = Array.from(
        new Set(
          (msgRows ?? [])
            .map((r: Record<string, unknown>) => {
              const conv = r['chat_conversations'] as
                | { member_id?: string }
                | null;
              return conv?.member_id ?? '';
            })
            .filter(Boolean),
        ),
      );

      let targetUserIds: string[] = [];
      if (memberIds.length > 0) {
        const { data: memberUsers } = await adminClient
          .from('users')
          .select('id')
          .in('member_id', memberIds)
          .eq('status', 'active');
        targetUserIds = (memberUsers ?? [])
          .map((u: { id: string }) => u.id)
          .filter((id) => id !== actor.id);
      }

      const title = bc.title
        ? `📢 ${bc.title}`
        : '📢 નંદ કિશોર મંડળ — સંદેશ';
      const sent = await sendFcmToUsers({
        adminClient,
        userIds: targetUserIds,
        title,
        body: bc.message_text,
        channelId: 'mandal_chat_alerts_v3',
        tag: `broadcast_${bc.id}`,
        imageUrl: bcImageUrl,
        data: {
          type: 'broadcast',
          broadcast_id: bc.id,
          route: '/my-chat',
        },
      });

      return json({ ok: true, sent });
    }

    if (kind === 'media_upload') {
      if (actorRow.role !== 'main_admin' && actorRow.role !== 'co_admin') {
        return json({ error: 'Forbidden' }, 403);
      }
      const mediaKind = String(bodyJson['media_kind'] ?? 'gallery');
      const itemTitle = String(bodyJson['title'] ?? '').trim();
      const eventId = String(bodyJson['event_id'] ?? '').trim();
      const imageUrl = String(bodyJson['image_url'] ?? '').trim() || null;

      const { data: activeUsers } = await adminClient
        .from('users')
        .select('id')
        .eq('status', 'active');
      const targetUserIds = (activeUsers ?? [])
        .map((u: { id: string }) => u.id)
        .filter((id) => id !== actor.id);

      const isVideo = mediaKind === 'video';
      const title = isVideo
        ? '🎬 નવો સત્સંગ વિડિઓ — નંદ કિશોર મંડળ'
        : '📸 નવા ગેલેરી ફોટા — નંદ કિશોર મંડળ';
      const body = itemTitle || (isVideo ? 'નવો વિડિઓ ઉમેરાયો છે.' : 'નવા ફોટા અપલોડ થયા છે.');
      const route = isVideo
        ? '/videos'
        : (eventId ? `/events/${eventId}` : '/gallery');

      const sent = await sendFcmToUsers({
        adminClient,
        userIds: targetUserIds,
        title,
        body,
        channelId: 'mandal_event_alerts_v2',
        tag: isVideo ? 'media_video' : 'media_gallery',
        imageUrl: isVideo ? null : imageUrl,
        data: {
          type: isVideo ? 'video_added' : 'gallery_added',
          event_id: eventId,
          route,
        },
      });

      return json({ ok: true, sent });
    }

    if (kind === 'notice') {
      if (actorRow.role !== 'main_admin' && actorRow.role !== 'co_admin') {
        return json({ error: 'Forbidden' }, 403);
      }
      const rawTitle = String(bodyJson['title'] ?? '').trim();
      const rawBody = String(bodyJson['body'] ?? '').trim();
      if (!rawTitle && !rawBody) {
        return json({ error: 'title or body required' }, 400);
      }
      const { data: activeUsers } = await adminClient
        .from('users')
        .select('id')
        .eq('status', 'active');
      const targetUserIds = (activeUsers ?? [])
        .map((u: { id: string }) => u.id)
        .filter((id) => id !== actor.id);

      const sent = await sendFcmToUsers({
        adminClient,
        userIds: targetUserIds,
        title: rawTitle ? `📢 ${rawTitle}` : '📢 મંડળ નોટિસ / સુવિચાર',
        body: rawBody || rawTitle,
        channelId: 'mandal_event_alerts_v2',
        tag: `notice_${Date.now()}`,
        data: {
          type: 'notice',
          route: '/notifications',
        },
      });
      return json({ ok: true, sent });
    }

    if (kind === 'seva_duty') {
      if (actorRow.role !== 'main_admin' && actorRow.role !== 'co_admin') {
        return json({ error: 'Forbidden' }, 403);
      }
      const sevaTitle = String(bodyJson['title'] ?? '').trim();
      const dateStr = String(bodyJson['date'] ?? '').trim();
      const timeStr = String(bodyJson['time'] ?? '').trim();
      const vibhag = String(bodyJson['vibhag'] ?? 'A').trim() === 'B' ? 'B' : 'A';
      const memberId = String(bodyJson['member_id'] ?? '').trim();

      let targetUserIds: string[] = [];
      if (memberId) {
        const { data: memberUsers } = await adminClient
          .from('users')
          .select('id')
          .eq('member_id', memberId)
          .eq('status', 'active');
        targetUserIds = (memberUsers ?? []).map((u: { id: string }) => u.id);
      } else {
        const { data: vibhagUsers } = await adminClient
          .from('users')
          .select('id')
          .eq('vibhag', vibhag)
          .eq('status', 'active');
        targetUserIds = (vibhagUsers ?? []).map((u: { id: string }) => u.id);
      }
      targetUserIds = targetUserIds.filter((id) => id !== actor.id);

      const bodyText = [dateStr, timeStr].filter(Boolean).join(' • ') || sevaTitle;
      const sent = await sendFcmToUsers({
        adminClient,
        userIds: targetUserIds,
        title: `🙏 સેવા સોંપણી: ${sevaTitle || 'નંદ કિશોર મંડળ'}`,
        body: bodyText,
        channelId: 'mandal_event_alerts_v2',
        tag: `seva_${memberId || vibhag}_${Date.now()}`,
        data: {
          type: 'seva_duty',
          route: '/seva',
        },
      });
      return json({ ok: true, sent });
    }

    if (kind === 'test_push') {
      const fcmConfigured = Boolean(
        (Deno.env.get('FCM_PROJECT_ID') ?? '') &&
        (Deno.env.get('FCM_CLIENT_EMAIL') ?? '') &&
        (Deno.env.get('FCM_PRIVATE_KEY') ?? ''),
      );
      const { data: callerTokens } = await adminClient
        .from('user_push_tokens')
        .select('token')
        .eq('user_id', actor.id)
        .eq('notifications_enabled', true);

      const tokenCount = (callerTokens ?? []).length;
      const sent = await sendFcmToUsers({
        adminClient,
        userIds: [actor.id],
        title: '🔔 ટેસ્ટ નોટિફિકેશન — નંદ કિશોર મંડળ',
        body: 'જય સ્વામિનારાયણ 🙏 તમારા ફોનમાં Push નોટિફિકેશન બરાબર કામ કરી રહ્યું છે!',
        channelId: 'mandal_chat_alerts_v3',
        tag: `test_push_${Date.now()}`,
        data: {
          type: 'test_push',
          route: '/notifications',
        },
      });

      return json({
        ok: true,
        sent,
        tokens_found: tokenCount,
        fcm_configured: fcmConfigured,
      });
    }

    return json({ error: 'Unsupported notification kind' }, 400);
  } catch (err) {
    const errMsg = err instanceof Error ? err.message : String(err);
    return json({ error: errMsg }, 500);
  }
});
