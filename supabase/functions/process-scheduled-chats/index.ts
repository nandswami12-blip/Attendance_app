import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-cron-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

interface ScheduledJob {
  id: string;
  job_type: 'event_new' | 'event_update' | 'event_cancelled' | 'absent_reminder';
  member_id: string;
  event_id: string | null;
  payload: Record<string, unknown>;
  status: string;
  retry_count: number;
  max_retries: number;
  scheduled_for: string;
  locked_at: string | null;
  idempotency_key: string;
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function formatTime12Hour(rawTime: string): string {
  const trimmed = rawTime.trim();
  if (!trimmed) return '';
  if (/(am|pm)/i.test(trimmed)) return trimmed;
  const match = trimmed.match(/^(\d{1,2}):(\d{2})(?::\d{2})?$/);
  if (!match) return trimmed;
  const h = parseInt(match[1], 10);
  const m = parseInt(match[2], 10);
  if (Number.isNaN(h) || Number.isNaN(m) || h > 23 || m > 59) return trimmed;
  const period = h >= 12 ? 'PM' : 'AM';
  const h12 = h % 12 === 0 ? 12 : h % 12;
  return `${h12}:${String(m).padStart(2, '0')} ${period}`;
}

function buildMessageText(job: ScheduledJob): string {
  const p = job.payload ?? {};
  const lang = String(p['language_code'] ?? 'en') === 'gu' ? 'gu' : 'en';
  const title = String(p['event_name'] ?? '');
  const date = String(p['event_date'] ?? '');
  const time = formatTime12Hour(String(p['event_time'] ?? ''));
  const venue = String(p['venue'] ?? '');
  const description = String(p['description'] ?? '').trim();
  const memberName = String(p['member_name'] ?? '').trim();

  if (job.job_type === 'event_new') {
    if (lang === 'gu') {
      const lines = [
        'જય સ્વામિનારાયણ 🙏',
        `નવો ઉત્સવ / કાર્યક્રમ જાહેર થયો છે: *${title}*`,
        `તારીખ: ${date}`,
        time ? `સમય: ${time}` : '',
        venue ? `સ્થળ: ${venue}` : '',
        description ? `વિગત: ${description}` : '',
      ].filter(Boolean);
      return lines.join('\n');
    }
    const lines = [
      'Jay Swaminarayan 🙏',
      `New Event Announced: *${title}*`,
      `Date: ${date}`,
      time ? `Time: ${time}` : '',
      venue ? `Venue: ${venue}` : '',
      description ? `Details: ${description}` : '',
    ].filter(Boolean);
    return lines.join('\n');
  }

  if (job.job_type === 'event_cancelled' || p['event_status'] === 'cancelled' || p['is_cancelled'] === true) {
    if (lang === 'gu') {
      const lines = [
        'જય સ્વામિનારાયણ 🙏',
        `કાર્યક્રમ રદ કરવામાં આવ્યો છે: *${title}*`,
        `તારીખ: ${date}`,
        venue ? `સ્થળ: ${venue}` : '',
      ].filter(Boolean);
      return lines.join('\n');
    }
    const lines = [
      'Jay Swaminarayan 🙏',
      `Event Cancelled: *${title}*`,
      `Date: ${date}`,
      venue ? `Venue: ${venue}` : '',
    ].filter(Boolean);
    return lines.join('\n');
  }

  if (job.job_type === 'event_update') {
    if (lang === 'gu') {
      const lines = [
        'જય સ્વામિનારાયણ 🙏',
        `કાર્યક્રમની વિગતમાં ફેરફાર થયો છે: *${title}*`,
        `તારીખ: ${date}`,
        time ? `સમય: ${time}` : '',
        venue ? `સ્થળ: ${venue}` : '',
        description ? `વિગત: ${description}` : '',
      ].filter(Boolean);
      return lines.join('\n');
    }
    const lines = [
      'Jay Swaminarayan 🙏',
      `Event Details Updated: *${title}*`,
      `Date: ${date}`,
      time ? `Time: ${time}` : '',
      venue ? `Venue: ${venue}` : '',
      description ? `Details: ${description}` : '',
    ].filter(Boolean);
    return lines.join('\n');
  }

  // absent_reminder
  if (lang === 'gu') {
    const greeting = memberName ? `જય સ્વામિનારાયણ ${memberName} 🙏` : 'જય સ્વામિનારાયણ 🙏';
    return `${greeting}\nગઈકાલના કાર્યક્રમ "${title}" (${date}) માં આપની ગેરહાજરી નોંધાઈ હતી. આવનારા ઉત્સવમાં આપની ઉપસ્થિતિની આશા છે.`;
  }
  const greeting = memberName ? `Jay Swaminarayan ${memberName} 🙏` : 'Jay Swaminarayan 🙏';
  return `${greeting}\nWe missed you at "${title}" on ${date}. We look forward to seeing you at the upcoming Sabha/Utsav.`;
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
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

function buildPushTitle(job: ScheduledJob): string {
  const lang = String(job.payload?.['language_code'] ?? 'en') === 'gu' ? 'gu' : 'en';
  switch (job.job_type) {
    case 'event_new':
      return lang === 'gu' ? 'નવો કાર્યક્રમ — નંદ કિશોર મંડળ' : 'New Event — Nand Kishor Mandal';
    case 'event_update':
      return lang === 'gu' ? 'કાર્યક્રમ અપડેટ — નંદ કિશોર મંડળ' : 'Event Updated — Nand Kishor Mandal';
    case 'event_cancelled':
      return lang === 'gu' ? 'કાર્યક્રમ રદ — નંદ કિશોર મંડળ' : 'Event Cancelled — Nand Kishor Mandal';
    case 'absent_reminder':
    default:
      return lang === 'gu' ? 'હાજરી રિમાઇન્ડર — નંદ કિશોર મંડળ' : 'Attendance Reminder — Nand Kishor Mandal';
  }
}

async function sendFcmPushBestEffort(
  adminClient: ReturnType<typeof createClient>,
  job: ScheduledJob,
  messageText: string,
  fcmConfig: { projectId: string; clientEmail: string; privateKey: string; accessToken?: string },
): Promise<void> {
  if (!fcmConfig.projectId || !fcmConfig.clientEmail || !fcmConfig.privateKey) {
    return;
  }
  try {
    const { data: userRows } = await adminClient
      .from('users')
      .select('id')
      .eq('member_id', job.member_id)
      .eq('status', 'active');

    const userIds = (userRows ?? []).map((u: { id: string }) => u.id);
    if (userIds.length === 0) return;

    const { data: tokenRows } = await adminClient
      .from('user_push_tokens')
      .select('token')
      .in('user_id', userIds)
      .eq('notifications_enabled', true);

    const tokens = (tokenRows ?? []).map((t: { token: string }) => t.token);
    if (tokens.length === 0) return;

    if (!fcmConfig.accessToken) {
      fcmConfig.accessToken = await getFcmAccessToken(
        fcmConfig.clientEmail,
        fcmConfig.privateKey,
      );
    }

    const title = buildPushTitle(job);
    const body = messageText.length > 220 ? `${messageText.slice(0, 217)}...` : messageText;
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${fcmConfig.projectId}/messages:send`;
    const isEventJob =
      job.job_type === 'event_new' ||
      job.job_type === 'event_update' ||
      job.job_type === 'event_cancelled';
    const route =
      isEventJob && job.event_id ? `/events/${job.event_id}` : '/my-chat';
    const tag = isEventJob
      ? `event_${job.event_id ?? job.id}`
      : `absent_${job.id}`;

    for (const token of tokens) {
      const res = await fetch(fcmUrl, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${fcmConfig.accessToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title, body },
            android: {
              priority: 'high',
              notification: {
                channel_id: isEventJob ? 'mandal_event_alerts_v2' : 'mandal_chat_alerts_v3',
                tag,
                sound: 'default',
                notification_priority: 'PRIORITY_MAX',
                visibility: 'PUBLIC',
                default_sound: true,
                default_vibrate_timings: true,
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
            data: {
              type: job.job_type,
              event_id: job.event_id ?? '',
              route,
            },
          },
        }),
      });
      if (res.status === 404 || res.status === 400) {
        const errBody = await res.text();
        if (errBody.includes('UNREGISTERED')) {
          await adminClient.from('user_push_tokens').delete().eq('token', token);
        }
      }
    }
  } catch (pushErr) {
    // Push failure must NEVER block or roll back delivered chat messages.
    console.warn(`[process-scheduled-chats] FCM push skipped for job ${job.id}:`, pushErr);
  }
}

interface BirthdayAlertRow {
  member_id: string;
  full_name: string;
  mobile_number: string;
  vibhag: string;
  birthday_date: string;
}

async function sendTomorrowBirthdayAdminPushes(
  adminClient: ReturnType<typeof createClient>,
  fcmConfig: { projectId: string; clientEmail: string; privateKey: string; accessToken?: string },
): Promise<number> {
  const { data: alerts, error: claimErr } = await adminClient.rpc(
    'claim_tomorrow_birthday_alerts',
  );
  if (claimErr) {
    console.warn('[process-scheduled-chats] Birthday alert claim error:', claimErr.message);
    return 0;
  }

  const rows = (alerts ?? []) as BirthdayAlertRow[];
  if (rows.length === 0) return 0;

  if (!fcmConfig.projectId || !fcmConfig.clientEmail || !fcmConfig.privateKey) {
    return rows.length;
  }

  try {
    const { data: adminUsers } = await adminClient
      .from('users')
      .select('id')
      .eq('role', 'main_admin')
      .eq('status', 'active');

    const adminIds = (adminUsers ?? []).map((u: { id: string }) => u.id);
    if (adminIds.length === 0) return rows.length;

    const { data: tokenRows } = await adminClient
      .from('user_push_tokens')
      .select('token')
      .in('user_id', adminIds)
      .eq('notifications_enabled', true);

    const tokens = (tokenRows ?? []).map((t: { token: string }) => t.token);
    if (tokens.length === 0) return rows.length;

    if (!fcmConfig.accessToken) {
      fcmConfig.accessToken = await getFcmAccessToken(
        fcmConfig.clientEmail,
        fcmConfig.privateKey,
      );
    }

    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${fcmConfig.projectId}/messages:send`;

    for (const row of rows) {
      const title = '🎂 આવતીકાલે જન્મદિવસ (Birthday Tomorrow)';
      const body = `આવતીકાલે ${row.full_name} (વિભાગ ${row.vibhag}) નો જન્મદિવસ છે! 📱 ${row.mobile_number}`;

      for (const token of tokens) {
        const res = await fetch(fcmUrl, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${fcmConfig.accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token,
              notification: { title, body },
              android: {
                priority: 'high',
                notification: {
                  channel_id: 'mandal_event_alerts_v2',
                  tag: `bday_tmrw_${row.member_id}`,
                  sound: 'default',
                  notification_priority: 'PRIORITY_MAX',
                  visibility: 'PUBLIC',
                  default_sound: true,
                  default_vibrate_timings: true,
                },
              },
              data: {
                type: 'birthday_tomorrow',
                member_id: row.member_id,
                route: '/notifications',
              },
            },
          }),
        });
        if (res.status === 404 || res.status === 400) {
          const errBody = await res.text();
          if (errBody.includes('UNREGISTERED')) {
            await adminClient.from('user_push_tokens').delete().eq('token', token);
          }
        }
      }
    }
  } catch (pushErr) {
    console.warn('[process-scheduled-chats] Birthday FCM push skipped:', pushErr);
  }

  return rows.length;
}

interface MemberBirthdayRow {
  member_id: string;
  user_id: string;
  full_name: string;
  vibhag: string;
  language_code: string;
  birthday_date: string;
}

async function sendTodayBirthdayMemberWishes(
  adminClient: ReturnType<typeof createClient>,
  fcmConfig: { projectId: string; clientEmail: string; privateKey: string; accessToken?: string },
): Promise<number> {
  const { data: rowsRaw, error } = await adminClient.rpc(
    'claim_today_member_birthdays',
  );
  if (error) {
    console.warn('[process-scheduled-chats] Member birthday wish claim error:', error.message);
    return 0;
  }

  const rows = (rowsRaw ?? []) as MemberBirthdayRow[];
  if (rows.length === 0) return 0;

  if (!fcmConfig.projectId || !fcmConfig.clientEmail || !fcmConfig.privateKey) {
    return rows.length;
  }

  try {
    if (!fcmConfig.accessToken) {
      fcmConfig.accessToken = await getFcmAccessToken(
        fcmConfig.clientEmail,
        fcmConfig.privateKey,
      );
    }
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${fcmConfig.projectId}/messages:send`;

    for (const row of rows) {
      if (!row.user_id) continue;
      const { data: tokenRows } = await adminClient
        .from('user_push_tokens')
        .select('token')
        .eq('user_id', row.user_id)
        .eq('notifications_enabled', true);

      const tokens = (tokenRows ?? []).map((t: { token: string }) => t.token);
      if (tokens.length === 0) continue;

      const isEn = row.language_code === 'en';
      const title = isEn
        ? `🎂 Happy Birthday ${row.full_name}!`
        : `🎂 જન્મદિવસની શુભેચ્છા ${row.full_name}!`;
      const body = isEn
        ? 'Jay Swaminarayan 🙏 Warmest Birthday Wishes from Nand Kishor Mandal Loyadham!'
        : 'જય સ્વામિનારાયણ 🙏 નંદ કિશોર મંડળ લોયાધામ તરફથી જન્મદિવસની હાર્દિક શુભેચ્છા!';

      for (const token of tokens) {
        const res = await fetch(fcmUrl, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${fcmConfig.accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token,
              notification: { title, body },
              android: {
                priority: 'high',
                notification: {
                  channel_id: 'mandal_event_alerts_v2',
                  tag: `bday_wish_${row.member_id}`,
                  sound: 'default',
                  notification_priority: 'PRIORITY_MAX',
                  visibility: 'PUBLIC',
                  default_sound: true,
                  default_vibrate_timings: true,
                },
              },
              data: {
                type: 'birthday_wish',
                member_id: row.member_id,
                route: '/my-chat',
              },
            },
          }),
        });
        if (res.status === 404 || res.status === 400) {
          const errBody = await res.text();
          if (errBody.includes('UNREGISTERED')) {
            await adminClient.from('user_push_tokens').delete().eq('token', token);
          }
        }
      }
    }
  } catch (pushErr) {
    console.warn('[process-scheduled-chats] Member birthday wish push error:', pushErr);
  }

  return rows.length;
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
    const cronSecret = Deno.env.get('CRON_SECRET') ?? '';

    const adminClient = createClient(supabaseUrl, serviceKey);

    // Authorization:
    // 1. Scheduled cron via x-cron-secret
    // 2. Service-role bearer token
    // 3. Authenticated active Main Admin ONLY (Co-Admins & Members denied)
    const reqCronSecret = req.headers.get('x-cron-secret') ?? '';
    const authHeader = req.headers.get('Authorization') ?? '';
    const isCronAuthorized = cronSecret.length > 0 && reqCronSecret === cronSecret;
    const isServiceBearer = authHeader === `Bearer ${serviceKey}`;
    let actorUserId: string | null = null;

    if (!isCronAuthorized && !isServiceBearer) {
      const userClient = createClient(supabaseUrl, anonKey, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data: { user: actor } } = await userClient.auth.getUser();
      if (!actor) {
        return json({ error: 'Unauthenticated' }, 401);
      }
      actorUserId = actor.id;

      const { data: actorRow, error: actorErr } = await adminClient
        .from('users')
        .select('role, status')
        .eq('id', actor.id)
        .maybeSingle();

      if (actorErr || !actorRow || actorRow.status !== 'active') {
        return json({ error: 'Account inactive or not found' }, 403);
      }
      if (actorRow.role !== 'main_admin') {
        let allowedCoAdmin = false;
        if (actorRow.role === 'co_admin') {
          const { data: permRow } = await adminClient
            .from('roles_permissions')
            .select('can_create_event, can_edit_event, can_cancel_event')
            .eq('user_id', actor.id)
            .maybeSingle();
          allowedCoAdmin = Boolean(
            permRow?.can_create_event ||
              permRow?.can_edit_event ||
              permRow?.can_cancel_event,
          );
        }
        if (!allowedCoAdmin) {
          return json({ error: 'Forbidden: event admin or scheduler secret required' }, 403);
        }
      }
    }

    // Atomically claim due pending/failed jobs and reclaim stale processing locks (>5 min)
    const { data: claimedJobs, error: claimErr } = await adminClient.rpc(
      'claim_due_scheduled_chat_jobs',
      { p_limit: 50, p_stale_lock_minutes: 5 },
    );

    if (claimErr) {
      return json({ error: `Claim failed: ${claimErr.message}` }, 500);
    }

    const jobs = (claimedJobs ?? []) as ScheduledJob[];
    const fcmConfig = {
      projectId: Deno.env.get('FCM_PROJECT_ID') ?? '',
      clientEmail: Deno.env.get('FCM_CLIENT_EMAIL') ?? '',
      privateKey: Deno.env.get('FCM_PRIVATE_KEY') ?? '',
      accessToken: undefined as string | undefined,
    };
    let processed = 0;
    let sent = 0;
    let duplicateSkipped = 0;
    let cancelled = 0;
    let staleSkipped = 0;
    let notFound = 0;
    let failed = 0;
    let deadLetter = 0;
    const errors: string[] = [];

    const eventSummaryMap = new Map<string, { job: ScheduledJob; text: string }>();

    for (const job of jobs) {
      processed++;
      try {
        const messageText = buildMessageText(job);
        const { data: outcome, error: deliverErr } = await adminClient.rpc(
          'deliver_scheduled_chat_job',
          {
            p_job_id: job.id,
            p_message_text: messageText,
            p_sender_name: 'Nand Kishor Mandal',
            p_expected_locked_at: job.locked_at,
          },
        );

        if (deliverErr) {
          throw new Error(deliverErr.message);
        }

        if (outcome === 'sent') {
          sent++;
          await sendFcmPushBestEffort(adminClient, job, messageText, fcmConfig);
          if (
            job.event_id &&
            (job.job_type === 'event_new' ||
              job.job_type === 'event_update' ||
              job.job_type === 'event_cancelled') &&
            !eventSummaryMap.has(`${job.job_type}:${job.event_id}`)
          ) {
            eventSummaryMap.set(`${job.job_type}:${job.event_id}`, {
              job,
              text: messageText,
            });
          }
        } else if (outcome === 'duplicate_skipped') {
          duplicateSkipped++;
        } else if (outcome === 'cancelled') {
          cancelled++;
        } else if (outcome === 'not_processing' || outcome === 'stale_lock') {
          staleSkipped++;
        } else if (outcome === 'not_found') {
          // Non-retryable: job row no longer exists
          notFound++;
        } else {
          throw new Error(`Unexpected delivery outcome: ${String(outcome)}`);
        }
      } catch (err) {
        const errMsg = err instanceof Error ? err.message : String(err);
        errors.push(`${job.id}: ${errMsg}`);

        const { data: failStatus, error: failErr } = await adminClient.rpc(
          'fail_scheduled_chat_job',
          {
            p_job_id: job.id,
            p_error: errMsg,
            p_expected_locked_at: job.locked_at,
          },
        );

        if (failErr) {
          errors.push(`${job.id} fail_rpc: ${failErr.message}`);
          failed++;
        } else if (failStatus === 'dead_letter') {
          deadLetter++;
        } else if (
          failStatus === 'not_processing' ||
          failStatus === 'stale_lock'
        ) {
          staleSkipped++;
        } else if (failStatus === 'not_found') {
          notFound++;
        } else {
          failed++;
        }
      }
    }

    // Also notify non-member Admins/Co-Admins (without linked member_id) once per event
    if (
      eventSummaryMap.size > 0 &&
      fcmConfig.projectId &&
      fcmConfig.clientEmail &&
      fcmConfig.privateKey
    ) {
      try {
        const { data: adminRows } = await adminClient
          .from('users')
          .select('id, role, vibhag, member_id')
          .in('role', ['main_admin', 'co_admin'])
          .eq('status', 'active')
          .is('member_id', null);

        if (adminRows && adminRows.length > 0) {
          if (!fcmConfig.accessToken) {
            fcmConfig.accessToken = await getFcmAccessToken(
              fcmConfig.clientEmail,
              fcmConfig.privateKey,
            );
          }
          const fcmUrl = `https://fcm.googleapis.com/v1/projects/${fcmConfig.projectId}/messages:send`;

          for (const { job, text } of eventSummaryMap.values()) {
            const eventVibhag = String(job.payload?.['vibhag'] ?? 'A');
            const targetAdminIds = adminRows
              .filter(
                (a: { id: string; role: string; vibhag: string | null }) =>
                  a.id !== actorUserId &&
                  (a.role === 'main_admin' || !a.vibhag || a.vibhag === eventVibhag),
              )
              .map((a: { id: string }) => a.id);

            if (targetAdminIds.length === 0) continue;
            const { data: tokenRows } = await adminClient
              .from('user_push_tokens')
              .select('token')
              .in('user_id', targetAdminIds)
              .eq('notifications_enabled', true);

            const tokens = (tokenRows ?? []).map((t: { token: string }) => t.token);
            if (tokens.length === 0) continue;

            const title = buildPushTitle(job);
            const body = text.length > 220 ? `${text.slice(0, 217)}...` : text;
            for (const token of tokens) {
              await fetch(fcmUrl, {
                method: 'POST',
                headers: {
                  Authorization: `Bearer ${fcmConfig.accessToken}`,
                  'Content-Type': 'application/json',
                },
                body: JSON.stringify({
                  message: {
                    token,
                    notification: { title, body },
                    android: {
                      priority: 'high',
                      notification: {
                        channel_id: 'mandal_events_channel',
                        tag: `event_${job.event_id ?? job.id}`,
                        sound: 'default',
                        notification_priority: 'PRIORITY_MAX',
                        visibility: 'PUBLIC',
                        default_sound: true,
                        default_vibrate_timings: true,
                      },
                    },
                    data: {
                      type: job.job_type,
                      event_id: job.event_id ?? '',
                      route: job.event_id ? `/events/${job.event_id}` : '/events',
                    },
                  },
                }),
              });
            }
          }
        }
      } catch (adminPushErr) {
        console.warn('[process-scheduled-chats] Non-member admin event push error:', adminPushErr);
      }
    }

    const birthdayAlertsSent = await sendTomorrowBirthdayAdminPushes(
      adminClient,
      fcmConfig,
    );
    const birthdayWishesSent = await sendTodayBirthdayMemberWishes(
      adminClient,
      fcmConfig,
    );

    return json({
      processed,
      sent,
      duplicate_skipped: duplicateSkipped,
      cancelled,
      stale_skipped: staleSkipped,
      not_found: notFound,
      failed,
      dead_letter: deadLetter,
      birthday_alerts_sent: birthdayAlertsSent,
      birthday_wishes_sent: birthdayWishesSent,
      errors,
    });
  } catch (err) {
    const errMsg = err instanceof Error ? err.message : String(err);
    return json({ error: errMsg }, 500);
  }
});
