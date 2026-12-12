import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';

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

class LocalNotificationHelper {
  LocalNotificationHelper._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (kIsWeb || _initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      const settings = InitializationSettings(android: androidInit, iOS: iosInit);
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {
      // Ignore on unsupported platforms
    }
  }

  static Future<void> showNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    if (!_initialized) await init();
    try {
      const androidDetails = AndroidNotificationDetails(
        'mandal_events_channel',
        'Mandal Events & Reminders',
        importance: Importance.high,
        priority: Priority.high,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        details,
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

  final seenIds = <String>{};
  bool firstBatch = true;

  return Supabase.instance.client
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
              LocalNotificationHelper.showNotification(
                title: item.title,
                body: item.body,
              );
            }
          }
        }
        return items;
      });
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
