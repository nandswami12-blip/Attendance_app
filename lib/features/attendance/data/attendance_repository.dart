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
    return resilientRealtimeStream(
      () => _client
          .from('attendance')
          .stream(primaryKey: ['id'])
          .eq('event_id', eventId)
          .map((rows) => rows.map(AttendanceRecord.fromMap).toList()),
      restFallback: () async {
        final rows = await SupabaseConfig.runWithAuthRetry(
          () => _client.from('attendance').select().eq('event_id', eventId),
        );
        return (rows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(AttendanceRecord.fromMap)
            .toList();
      },
    );
  }

  Stream<List<AttendanceRecord>> watchMemberAttendanceHistory(String memberId) {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return resilientRealtimeStream(
      () => _client
          .from('attendance')
          .stream(primaryKey: ['id'])
          .eq('member_id', memberId)
          .map((rows) {
            final list = rows.map(AttendanceRecord.fromMap).toList();
            list.sort((a, b) => b.eventDate.compareTo(a.eventDate));
            return list;
          }),
      restFallback: () async {
        final rows = await SupabaseConfig.runWithAuthRetry(
          () => _client
              .from('attendance')
              .select()
              .eq('member_id', memberId)
              .order('event_date', ascending: false),
        );
        return (rows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(AttendanceRecord.fromMap)
            .toList();
      },
    );
  }

  /// Paginated, scoped fetch for attendance dashboard and reports (replaces
  /// unbounded full-table Realtime streaming while fetching all matching rows).
  Future<List<AttendanceRecord>> fetchScopedAttendance({
    String? eventId,
    String? memberId,
    DateTime? startDate,
    DateTime? endDate,
    int pageSize = 500,
  }) async {
    if (!SupabaseConfig.isConfigured) return [];
    await SupabaseConfig.ensureFreshSession();

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';

    final results = <AttendanceRecord>[];
    final seenIds = <String>{};
    var offset = 0;

    while (true) {
      var query = _client.from('attendance').select();
      if (eventId != null && eventId.isNotEmpty) {
        query = query.eq('event_id', eventId);
      }
      if (memberId != null && memberId.isNotEmpty) {
        query = query.eq('member_id', memberId);
      }
      if (startDate != null) {
        query = query.gte('event_date', fmtDate(startDate));
      }
      if (endDate != null) {
        query = query.lte('event_date', fmtDate(endDate));
      }

      final rows = await SupabaseConfig.runWithAuthRetry(
        () => query
            .order('event_date', ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1),
      );

      final page = (rows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(AttendanceRecord.fromMap)
          .toList();

      for (final rec in page) {
        if (seenIds.add(rec.id)) {
          results.add(rec);
        }
      }

      if (page.length < pageSize) break;
      offset += pageSize;
    }

    return results;
  }

  Future<void> saveAttendanceBatch({
    required MandalEvent event,
    required List<Map<String, dynamic>> entries,
    required bool markCompleted,
  }) async {
    // Next-day 09:00 AM IST absent reminders are enqueued/reconciled
    // atomically inside save_event_attendance.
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

  /// Marks the currently signed-in member as Present for [eventId] via
  /// self QR check-in.
  Future<Map<String, dynamic>> scanEventQrAttendance(String eventId) async {
    final res = await _client.rpc(
      'scan_event_qr_attendance',
      params: {'p_event_id': eventId},
    );
    return Map<String, dynamic>.from(res as Map);
  }
}
