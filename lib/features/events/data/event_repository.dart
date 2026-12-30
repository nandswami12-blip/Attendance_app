import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_repository.dart';
import '../../notifications/data/notification_service.dart';
import '../domain/event_model.dart';

final eventRepositoryProvider = Provider<EventRepository>((ref) {
  return EventRepository();
});

final eventsStreamProvider = StreamProvider<List<MandalEvent>>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) return Stream.value([]);
  return ref.watch(eventRepositoryProvider).watchEvents();
});

class EventRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<MandalEvent>> watchEvents() {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return resilientRealtimeStream(
      () => _client
          .from('events')
          .stream(primaryKey: ['id'])
          .order('event_date', ascending: false)
          .map((rows) {
            final list = rows.map(MandalEvent.fromMap).toList();
            LocalNotificationHelper.syncEventReminderAlarms(list);
            return list;
          }),
      restFallback: () async {
        final rows = await SupabaseConfig.runWithAuthRetry(
          () => _client
              .from('events')
              .select()
              .order('event_date', ascending: false),
        );
        final list = (rows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(MandalEvent.fromMap)
            .toList();
        LocalNotificationHelper.syncEventReminderAlarms(list);
        return list;
      },
    );
  }

  Future<String> uploadEventBanner(String eventId, Uint8List bytes) async {
    final path =
        'event_banners/$eventId/banner_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from('member-photos').uploadBinary(
          path,
          bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _client.storage.from('member-photos').getPublicUrl(path);
    await _client.rpc('set_event_banner_url', params: {
      'p_event_id': eventId,
      'p_banner_url': url,
    });
    return url;
  }

  Future<String> createEvent({
    required String name,
    required String date,
    required String time,
    required String venue,
    required String description,
    String vibhag = 'A',
    bool notifyMembers = true,
    Uint8List? bannerBytes,
  }) async {
    dynamic id;
    if (notifyMembers) {
      id = await _client.rpc('create_event_record', params: {
        'p_name': name.trim(),
        'p_date': date.trim(),
        'p_time': time.trim(),
        'p_venue': venue.trim(),
        'p_description': description.trim(),
        'p_vibhag': vibhag == 'B' ? 'B' : 'A',
      });
    } else {
      try {
        id = await _client.rpc('create_event_record', params: {
          'p_name': name.trim(),
          'p_date': date.trim(),
          'p_time': time.trim(),
          'p_venue': venue.trim(),
          'p_description': description.trim(),
          'p_vibhag': vibhag == 'B' ? 'B' : 'A',
          'p_notify_members': false,
        });
      } catch (_) {
        // Fallback if migration 024 is not yet run on Supabase
        id = await _client.rpc('create_event_record', params: {
          'p_name': name.trim(),
          'p_date': date.trim(),
          'p_time': time.trim(),
          'p_venue': venue.trim(),
          'p_description': description.trim(),
          'p_vibhag': vibhag == 'B' ? 'B' : 'A',
        });
      }
    }
    final eventId = id.toString();
    if (bannerBytes != null) {
      await uploadEventBanner(eventId, bannerBytes);
    }
    if (notifyMembers) {
      // Notification jobs are enqueued atomically inside create_event_record;
      // trigger immediate dispatch best-effort (10-min cron delivers otherwise).
      final result =
          await ChatRepository(_client).triggerScheduledChatDispatch();
      if (result.dispatchError != null) {
        debugPrint(
          '[EventRepository] Event $eventId created & queued; '
          'immediate dispatch deferred: ${result.dispatchError}',
        );
      }
    }
    return eventId;
  }

  Future<void> clearEventBanner(String eventId) async {
    await _client.rpc('set_event_banner_url', params: {
      'p_event_id': eventId,
      'p_banner_url': '',
    });
  }

  Future<void> updateEvent({
    required String eventId,
    required String name,
    required String date,
    required String time,
    required String venue,
    required String description,
    required EventStatus status,
    String? vibhag,
    bool notifyMembers = true,
    Uint8List? bannerBytes,
    bool removeBanner = false,
  }) async {
    await _client.rpc('update_event_record', params: {
      'p_event_id': eventId,
      'p_name': name.trim(),
      'p_date': date.trim(),
      'p_time': time.trim(),
      'p_venue': venue.trim(),
      'p_description': description.trim(),
      'p_status': status.value,
      'p_vibhag': vibhag,
      'p_notify_members': notifyMembers,
    });
    if (bannerBytes != null) {
      await uploadEventBanner(eventId, bannerBytes);
    } else if (removeBanner) {
      await clearEventBanner(eventId);
    }
    if (notifyMembers) {
      // Update notification jobs are enqueued atomically inside update_event_record;
      // trigger immediate dispatch best-effort (10-min cron delivers otherwise).
      final result =
          await ChatRepository(_client).triggerScheduledChatDispatch();
      if (result.dispatchError != null) {
        debugPrint(
          '[EventRepository] Event $eventId updated & queued; '
          'immediate dispatch deferred: ${result.dispatchError}',
        );
      }
    }
  }

  Future<void> deleteEvent(String eventId) async {
    await _client.rpc('delete_event_record', params: {
      'p_event_id': eventId,
    });
  }
}
