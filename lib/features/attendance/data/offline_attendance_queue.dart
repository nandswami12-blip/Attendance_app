import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../events/domain/event_model.dart';
import 'attendance_repository.dart';

class OfflineAttendanceItem {
  final String eventId;
  final String eventName;
  final String eventDate;
  final String vibhag;
  final bool markCompleted;
  final List<Map<String, dynamic>> entries;
  final DateTime queuedAt;

  const OfflineAttendanceItem({
    required this.eventId,
    required this.eventName,
    required this.eventDate,
    required this.vibhag,
    required this.markCompleted,
    required this.entries,
    required this.queuedAt,
  });

  Map<String, dynamic> toJson() => {
        'eventId': eventId,
        'eventName': eventName,
        'eventDate': eventDate,
        'vibhag': vibhag,
        'markCompleted': markCompleted,
        'entries': entries,
        'queuedAt': queuedAt.toIso8601String(),
      };

  factory OfflineAttendanceItem.fromJson(Map<String, dynamic> map) {
    final rawEntries = (map['entries'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return OfflineAttendanceItem(
      eventId: map['eventId'] as String? ?? '',
      eventName: map['eventName'] as String? ?? '',
      eventDate: map['eventDate'] as String? ?? '',
      vibhag: map['vibhag'] as String? ?? 'A',
      markCompleted: map['markCompleted'] as bool? ?? false,
      entries: rawEntries,
      queuedAt: DateTime.tryParse(map['queuedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Persists unsynced attendance batches locally when the device is offline,
/// and replays them automatically once connectivity returns.
class OfflineAttendanceQueue {
  OfflineAttendanceQueue._();

  static const _prefsKey = 'nkm_offline_attendance_queue_v1';
  static bool _isSyncing = false;

  static bool isLikelyNetworkError(Object error) {
    if (error is TimeoutException) return true;
    final msg = error.toString().toLowerCase();
    return msg.contains('socketexception') ||
        msg.contains('failed host lookup') ||
        msg.contains('network is unreachable') ||
        msg.contains('connection refused') ||
        msg.contains('connection reset') ||
        msg.contains('connection closed') ||
        msg.contains('timed out') ||
        msg.contains('clientexception') ||
        msg.contains('handshakeexception') ||
        msg.contains('xmlhttprequest') ||
        msg.contains('no address associated') ||
        msg.contains('software caused connection abort') ||
        msg.contains('offline');
  }

  static Future<List<OfflineAttendanceItem>> getPendingItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (e) => OfflineAttendanceItem.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .where((item) => item.eventId.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveItems(List<OfflineAttendanceItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(
        _prefsKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
    }
  }

  static Future<OfflineAttendanceItem?> getForEvent(String eventId) async {
    final items = await getPendingItems();
    for (final item in items) {
      if (item.eventId == eventId) return item;
    }
    return null;
  }

  static Future<void> enqueue(OfflineAttendanceItem item) async {
    final items = await getPendingItems();
    items.removeWhere((e) => e.eventId == item.eventId);
    items.add(item);
    await _saveItems(items);
  }

  static Future<void> removeForEvent(String eventId) async {
    final items = await getPendingItems();
    final before = items.length;
    items.removeWhere((e) => e.eventId == eventId);
    if (items.length != before) {
      await _saveItems(items);
    }
  }

  /// Attempts to upload all pending batches. Returns the count synced.
  static Future<int> syncAll(AttendanceRepository repo) async {
    if (_isSyncing) return 0;
    _isSyncing = true;
    var synced = 0;
    try {
      final items = await getPendingItems();
      if (items.isEmpty) return 0;

      final remaining = <OfflineAttendanceItem>[];
      for (final item in items) {
        try {
          final event = MandalEvent(
            id: item.eventId,
            name: item.eventName,
            date: item.eventDate,
            time: '',
            venue: '',
            description: '',
            status: EventStatus.planned,
            attendanceStatus: EventAttendanceStatus.inProgress,
            vibhag: item.vibhag,
            createdBy: '',
          );
          await repo.saveAttendanceBatch(
            event: event,
            entries: item.entries,
            markCompleted: item.markCompleted,
          );
          synced++;
        } catch (e) {
          remaining.add(item);
          if (isLikelyNetworkError(e)) {
            // Stop early if we are still offline.
            final idx = items.indexOf(item);
            if (idx + 1 < items.length) {
              remaining.addAll(items.sublist(idx + 1));
            }
            break;
          }
        }
      }

      await _saveItems(remaining);
    } finally {
      _isSyncing = false;
    }
    return synced;
  }
}
