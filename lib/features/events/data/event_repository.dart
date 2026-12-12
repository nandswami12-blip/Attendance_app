import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../domain/event_model.dart';

final eventRepositoryProvider = Provider<EventRepository>((ref) {
  return EventRepository();
});

final eventsStreamProvider = StreamProvider<List<MandalEvent>>((ref) {
  return ref.watch(eventRepositoryProvider).watchEvents();
});

class EventRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<MandalEvent>> watchEvents() {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return _client
        .from('events')
        .stream(primaryKey: ['id'])
        .order('event_date', ascending: false)
        .map((rows) => rows.map(MandalEvent.fromMap).toList());
  }

  Future<String> createEvent({
    required String name,
    required String date,
    required String time,
    required String venue,
    required String description,
  }) async {
    final id = await _client.rpc('create_event_record', params: {
      'p_name': name.trim(),
      'p_date': date.trim(),
      'p_time': time.trim(),
      'p_venue': venue.trim(),
      'p_description': description.trim(),
    });
    return id.toString();
  }

  Future<void> updateEvent({
    required String eventId,
    required String name,
    required String date,
    required String time,
    required String venue,
    required String description,
    required EventStatus status,
  }) async {
    await _client.rpc('update_event_record', params: {
      'p_event_id': eventId,
      'p_name': name.trim(),
      'p_date': date.trim(),
      'p_time': time.trim(),
      'p_venue': venue.trim(),
      'p_description': description.trim(),
      'p_status': status.value,
    });
  }
}
