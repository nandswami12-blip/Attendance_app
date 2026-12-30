import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../../../core/config/supabase_config.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../events/domain/event_model.dart';

class AppNotificationItem {
  final String id;
  final String title;
  final String body;
  final String? eventId;
  final DateTime createdAt;

  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    this.eventId,
    required this.createdAt,
  });

  factory AppNotificationItem.fromMap(Map<String, dynamic> data) {
    return AppNotificationItem(
      id: data['id'] as String? ?? '',
      title: data['title'] as String? ?? '',
      body: data['body'] as String? ?? '',
      eventId: data['event_id'] as String?,
      createdAt: data['created_at'] != null
          ? (DateTime.tryParse(data['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  await LocalNotificationHelper.handleNotificationAction(response);
}

class LocalNotificationHelper {
  LocalNotificationHelper._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _tzInitialized = false;
  static String? activeConversationId;
  static void Function(String payload)? _onTapCallback;
  static String? _pendingTapPayload;
  static final Map<String, DateTime> _recentDedupe = {};
  static final Map<String, DateTime> _fcmConvShownAt = {};

  static void markFcmConversationShown(String convId) {
    if (convId.isEmpty) return;
    _fcmConvShownAt[convId] = DateTime.now();
  }

  static bool wasFcmConversationRecentlyShown(String convId) {
    final ts = _fcmConvShownAt[convId];
    if (ts == null) return false;
    return DateTime.now().difference(ts).inSeconds < 15;
  }

  static void setOnNotificationTap(void Function(String payload) callback) {
    _onTapCallback = callback;
    final pending = _pendingTapPayload;
    if (pending != null && pending.isNotEmpty) {
      _pendingTapPayload = null;
      callback(pending);
    }
  }

  static void handleTapPayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) return;
    final clean = payload.split('||').first.trim();
    if (clean.isEmpty) return;
    if (_onTapCallback != null) {
      _onTapCallback!(clean);
    } else {
      _pendingTapPayload = clean;
    }
  }

  static Future<void> handleNotificationAction(
      NotificationResponse response) async {
    final rawPayload = response.payload ?? '';
    final parts = rawPayload.split('||');
    final route = parts.isNotEmpty ? parts[0].trim() : '';
    final convId = parts.length > 1 ? parts[1].trim() : '';
    final actionId = response.actionId ?? '';

    if (actionId == 'reply_action' || actionId == 'mark_read_action') {
      if (convId.isEmpty || !SupabaseConfig.isConfigured) return;
      try {
        try {
          Supabase.instance.client;
        } catch (_) {
          await Supabase.initialize(
            url: SupabaseConfig.url,
            anonKey: SupabaseConfig.anonKey,
          );
        }
        final client = Supabase.instance.client;
        if (client.auth.currentUser == null) return;

        if (actionId == 'reply_action') {
          final replyText = (response.input ?? '').trim();
          if (replyText.isNotEmpty) {
            final res = await client.rpc(
              'send_private_chat_message',
              params: {
                'p_conversation_id': convId,
                'p_message_text': replyText,
                'p_idempotency_key':
                    'reply:${DateTime.now().microsecondsSinceEpoch}',
              },
            );
            final msgId = (res is Map) ? res['id']?.toString() : null;
            if (msgId != null && msgId.isNotEmpty) {
              try {
                await client.functions.invoke(
                  'send-push-notification',
                  body: {'kind': 'chat_message', 'message_id': msgId},
                );
              } catch (_) {}
            }
          }
        }

        await client.rpc(
          'mark_conversation_read',
          params: {'p_conversation_id': convId},
        );
        if (response.id != null) {
          await _plugin.cancel(response.id!);
        }
      } catch (e) {
        debugPrint('[NotificationAction] failed: $e');
      }
      return;
    }

    handleTapPayload(route);
  }

  static void _ensureTimezone() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    } catch (_) {
      // Fallback to default local
    }
    _tzInitialized = true;
  }

  static Future<void> init() async {
    if (kIsWeb || _initialized) return;
    _ensureTimezone();
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      const settings = InitializationSettings(android: androidInit, iOS: iosInit);
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (response) {
          handleNotificationAction(response);
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        handleTapPayload(launchDetails?.notificationResponse?.payload);
      }

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_chat_alerts_v3',
            'Mandal Chat & Broadcasts',
            description: 'Instant heads-up alerts for private and group chats',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_chat_alerts_v2',
            'Mandal Chat Alerts (Legacy)',
            description: 'Heads-up alerts for private and group chats',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_event_alerts_v2',
            'Mandal Events, Notices & Seva',
            description: 'Heads-up alerts for events, notices, birthdays, and seva',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_chat_channel',
            'Mandal Chat & Broadcast Messages',
            description: 'WhatsApp-style instant alerts for private and group chats',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_events_channel',
            'Mandal Events & Reminders',
            description: 'Heads-up alerts for new events and updates',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'mandal_event_alarm_channel',
            'Event Start Alarm (10 min before)',
            description: 'Alarm reminder 10 minutes before Mandal events start',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
          ),
        );
      }

      _initialized = true;
    } catch (_) {
      // Ignore on unsupported platforms
    }
  }

  static DateTime? _parseEventStart(String dateStr, String timeStr) {
    final date = DateTime.tryParse(dateStr.trim());
    if (date == null) return null;

    final t = timeStr.trim().toUpperCase();
    final amPmMatch =
        RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)$').firstMatch(t);
    int hour = 19;
    int minute = 0;

    if (amPmMatch != null) {
      hour = int.tryParse(amPmMatch.group(1) ?? '') ?? 19;
      minute = int.tryParse(amPmMatch.group(2) ?? '0') ?? 0;
      final period = amPmMatch.group(3);
      if (period == 'PM' && hour < 12) hour += 12;
      if (period == 'AM' && hour == 12) hour = 0;
    } else {
      final h24Match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(t);
      if (h24Match != null) {
        hour = int.tryParse(h24Match.group(1) ?? '') ?? 19;
        minute = int.tryParse(h24Match.group(2) ?? '0') ?? 0;
      }
    }

    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  static const String _oneHourReminderPrefKey = 'event_1h_reminder_enabled';

  static Future<bool> isOneHourReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_oneHourReminderPrefKey) ?? true;
  }

  static Future<void> setOneHourReminderEnabled(
    bool enabled,
    List<MandalEvent> events,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_oneHourReminderPrefKey, enabled);
    await syncEventReminderAlarms(events);
  }

  /// Schedules a 10-minute-before-event alarm and optional 1-hour-before reminder
  /// for all upcoming planned events, and cancels stale alarms.
  static Future<void> syncEventReminderAlarms(List<MandalEvent> events) async {
    if (kIsWeb) return;
    if (!_initialized) await init();
    if (!_initialized) return;

    try {
      // Request exact alarm permission if available on Android 13/14+
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestExactAlarmsPermission();

      final pending = await _plugin.pendingNotificationRequests();
      for (final p in pending) {
        if ((p.id >= 50000 && p.id < 60000) ||
            (p.id >= 60000 && p.id < 70000)) {
          await _plugin.cancel(p.id);
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final isGu = prefs.getString('selected_language_code') == 'gu';
      final enable1h = prefs.getBool(_oneHourReminderPrefKey) ?? true;

      final now = DateTime.now();
      for (final ev in events) {
        if (ev.status != EventStatus.planned) continue;
        final start = _parseEventStart(ev.date, ev.time);
        if (start == null) continue;
        final alarmAt = start.subtract(const Duration(minutes: 10));
        if (!alarmAt.isAfter(now)) continue;

        final notifId = 50000 + (ev.id.hashCode.abs() % 9000);
        final tzTime = tz.TZDateTime.from(alarmAt, tz.local);

        final androidDetails = AndroidNotificationDetails(
          'mandal_event_alarm_channel',
          isGu
              ? 'કાર્યક્રમ અલાર્મ (૧૦ મિનિટ પહેલાં)'
              : 'Event Start Alarm (10 min before)',
          channelDescription: isGu
              ? 'મંડળના કાર્યક્રમ શરૂ થવાના ૧૦ મિનિટ પહેલાંનું રિમાઇન્ડર અલાર્મ'
              : 'Alarm reminder 10 minutes before Mandal events start',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          enableVibration: true,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          fullScreenIntent: true,
        );
        const iosDetails = DarwinNotificationDetails(presentSound: true);
        final details = NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        );

        final title = isGu
            ? '⏰ ${ev.name} — ૧૦ મિનિટ બાકી છે!'
            : '⏰ ${ev.name} — 10 min remaining!';
        final body =
            '${ev.date} • ${ev.time}${ev.venue.isNotEmpty ? ' • ${ev.venue}' : ''}';
        final eventRoute = '/events/${ev.id}';

        try {
          await _plugin.zonedSchedule(
            notifId,
            title,
            body,
            tzTime,
            details,
            payload: eventRoute,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        } catch (_) {
          await _plugin.zonedSchedule(
            notifId,
            title,
            body,
            tzTime,
            details,
            payload: eventRoute,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }

        // 1-hour-before gentle reminder
        if (enable1h) {
          final remind1hAt = start.subtract(const Duration(hours: 1));
          if (remind1hAt.isAfter(now)) {
            final remind1hId = 60000 + (ev.id.hashCode.abs() % 9000);
            final tz1h = tz.TZDateTime.from(remind1hAt, tz.local);
            final details1h = NotificationDetails(
              android: AndroidNotificationDetails(
                'mandal_event_1h_channel',
                isGu
                    ? 'કાર્યક્રમ રિમાઇન્ડર (૧ કલાક પહેલાં)'
                    : 'Event Reminder (1 hr before)',
                channelDescription: isGu
                    ? 'મંડળના કાર્યક્રમ શરૂ થવાના ૧ કલાક પહેલાંની જાણ'
                    : 'Notification 1 hour before Mandal events start',
                importance: Importance.high,
                priority: Priority.high,
                playSound: true,
              ),
              iOS: const DarwinNotificationDetails(presentSound: true),
            );
            final title1h = isGu
                ? '🔔 ${ev.name} — ૧ કલાક બાકી છે'
                : '🔔 ${ev.name} — Starts in 1 hour';
            try {
              await _plugin.zonedSchedule(
                remind1hId,
                title1h,
                body,
                tz1h,
                details1h,
                payload: eventRoute,
                androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
                uiLocalNotificationDateInterpretation:
                    UILocalNotificationDateInterpretation.absoluteTime,
              );
            } catch (_) {
              await _plugin.zonedSchedule(
                remind1hId,
                title1h,
                body,
                tz1h,
                details1h,
                payload: eventRoute,
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                uiLocalNotificationDateInterpretation:
                    UILocalNotificationDateInterpretation.absoluteTime,
              );
            }
          }
        }
      }
    } catch (_) {
      // Ignore if notification permissions are not granted
    }
  }

  static Future<void> requestLocalPermission() async {
    if (kIsWeb) return;
    if (!_initialized) await init();
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
    } catch (_) {
      // Ignore on unsupported Android versions
    }
  }

  static bool _shouldDedupe(String? dedupeKey) {
    if (dedupeKey == null || dedupeKey.isEmpty) return false;
    final now = DateTime.now();
    _recentDedupe.removeWhere(
      (_, ts) => now.difference(ts).inSeconds > 20,
    );
    if (_recentDedupe.containsKey(dedupeKey)) {
      return true;
    }
    _recentDedupe[dedupeKey] = now;
    return false;
  }

  static Future<void> showNotification({
    required String title,
    required String body,
    bool isChat = false,
    String? payload,
    String? conversationId,
    String? dedupeKey,
    int? id,
  }) async {
    if (kIsWeb) return;
    if (_shouldDedupe(dedupeKey)) return;
    if (!_initialized) await init();
    try {
      final hasChatActions =
          isChat && conversationId != null && conversationId.isNotEmpty;
      final fullPayload = hasChatActions && payload != null
          ? '$payload||$conversationId'
          : payload;

      final androidDetails = AndroidNotificationDetails(
        isChat ? 'mandal_chat_alerts_v3' : 'mandal_event_alerts_v2',
        isChat ? 'Mandal Chat & Broadcasts' : 'Mandal Events, Notices & Seva',
        channelDescription: isChat
            ? 'Instant heads-up alerts for private and group chats'
            : 'Heads-up alerts for events, notices, birthdays, and seva',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        fullScreenIntent: isChat,
        ticker: title,
        visibility: NotificationVisibility.public,
        category: isChat
            ? AndroidNotificationCategory.message
            : AndroidNotificationCategory.event,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
        ),
        tag: payload,
        actions: hasChatActions
            ? const <AndroidNotificationAction>[
                AndroidNotificationAction(
                  'reply_action',
                  'જવાબ આપો / Reply',
                  showsUserInterface: false,
                  allowGeneratedReplies: true,
                  inputs: <AndroidNotificationActionInput>[
                    AndroidNotificationActionInput(
                      label: 'મેસેજ લખો...',
                    ),
                  ],
                ),
                AndroidNotificationAction(
                  'mark_read_action',
                  'વાંચ્યું (Read)',
                  showsUserInterface: false,
                ),
              ]
            : null,
      );
      final details = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id ?? (DateTime.now().millisecondsSinceEpoch & 0x7fffffff),
        title,
        body,
        details,
        payload: fullPayload,
      );
    } catch (_) {
      // Ignore if permission not granted
    }
  }
}

const String _kLastReadNotifKey = 'last_read_notification_ms';

final appNotificationsStreamProvider =
    StreamProvider<List<AppNotificationItem>>((ref) {
  if (!SupabaseConfig.isConfigured) return Stream.value([]);

  final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
  if (currentUser == null) return Stream.value([]);

  final seenIds = <String>{};
  bool firstBatch = true;

  return resilientRealtimeStream(
    () => Supabase.instance.client
        .from('app_notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(50)
        .map((rows) {
          final items = rows.map(AppNotificationItem.fromMap).toList();
          if (firstBatch) {
            seenIds.addAll(items.map((e) => e.id));
            firstBatch = false;
          } else {
            for (final item in items) {
              if (seenIds.add(item.id)) {
                final wrongVibhag = !currentUser.isMainAdmin &&
                    ((item.title.startsWith('[A] ') &&
                            currentUser.vibhag != 'A') ||
                        (item.title.startsWith('[B] ') &&
                            currentUser.vibhag != 'B'));
                if (!wrongVibhag) {
                  final routePayload = item.title.startsWith('🎬')
                      ? '/videos'
                      : (item.eventId != null
                          ? '/events/${item.eventId}'
                          : (item.title.startsWith('📸')
                              ? '/gallery'
                              : '/notifications'));
                  LocalNotificationHelper.showNotification(
                    title: item.title,
                    body: item.body,
                    payload: routePayload,
                    dedupeKey: item.eventId != null
                        ? 'event:${item.eventId}'
                        : 'notif:${item.id}',
                  );
                }
              }
            }
          }
          return items;
        }),
    restFallback: () async {
      final rows = await Supabase.instance.client
          .from('app_notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(50);
      return (rows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(AppNotificationItem.fromMap)
          .toList();
    },
  );
});

Future<void> markAllNotificationsRead() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_kLastReadNotifKey, DateTime.now().millisecondsSinceEpoch);
}

Future<int> countUnreadNotifications(List<AppNotificationItem> items) async {
  if (items.isEmpty) return 0;
  final prefs = await SharedPreferences.getInstance();
  final lastMs = prefs.getInt(_kLastReadNotifKey) ?? 0;
  return items
      .where((n) => n.createdAt.millisecondsSinceEpoch > lastMs)
      .length;
}
