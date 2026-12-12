import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../events/domain/event_model.dart';
import '../domain/attendance_model.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return AttendanceRepository();
});

final eventAttendanceStreamProvider =
    StreamProvider.family<List<AttendanceRecord>, String>((ref, eventId) {
  return ref.watch(attendanceRepositoryProvider).watchEventAttendance(eventId);
});

final memberAttendanceHistoryProvider =
    StreamProvider.family<List<AttendanceRecord>, String>((ref, memberId) {
  return ref
      .watch(attendanceRepositoryProvider)
      .watchMemberAttendanceHistory(memberId);
});

class AttendanceRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<AttendanceRecord>> watchEventAttendance(String eventId) {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return _client
        .from('attendance')
        .stream(primaryKey: ['id'])
        .eq('event_id', eventId)
        .map((rows) => rows.map(AttendanceRecord.fromMap).toList());
  }

  Stream<List<AttendanceRecord>> watchMemberAttendanceHistory(String memberId) {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return _client
        .from('attendance')
        .stream(primaryKey: ['id'])
        .eq('member_id', memberId)
        .map((rows) {
          final list = rows.map(AttendanceRecord.fromMap).toList();
          list.sort((a, b) => b.eventDate.compareTo(a.eventDate));
          return list;
        });
  }

  Future<void> saveAttendanceBatch({
    required MandalEvent event,
    required List<Map<String, dynamic>> entries,
    required bool markCompleted,
  }) async {
    await _client.rpc('save_event_attendance', params: {
      'p_event_id': event.id,
      'p_event_name': event.name,
      'p_event_date': event.date,
      'p_mark_completed': markCompleted,
      'p_entries': entries,
    });
  }

  Future<void> editPastAttendance({
    required String eventId,
    required String memberId,
    required AttendanceStatus newStatus,
    required AttendanceType? newType,
    required String reason,
  }) async {
    await _client.rpc('edit_past_attendance_record', params: {
      'p_event_id': eventId,
      'p_member_id': memberId,
      'p_status': newStatus.value,
      'p_attendance_type':
          newStatus == AttendanceStatus.present ? newType?.value : null,
      'p_reason': reason.trim(),
    });
  }
}
