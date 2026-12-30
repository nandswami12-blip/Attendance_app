enum AttendanceStatus {
  present('present'),
  absent('absent'),
  leave('leave');

  final String value;
  const AttendanceStatus(this.value);

  static AttendanceStatus fromString(String? raw) {
    switch (raw) {
      case 'present':
        return AttendanceStatus.present;
      case 'leave':
        return AttendanceStatus.leave;
      case 'absent':
      default:
        return AttendanceStatus.absent;
    }
  }
}

enum AttendanceType {
  online('online'),
  offline('offline');

  final String value;
  const AttendanceType(this.value);

  static AttendanceType? fromString(String? raw) {
    if (raw == 'online') return AttendanceType.online;
    if (raw == 'offline') return AttendanceType.offline;
    return null;
  }
}

class AttendanceRecord {
  final String id;
  final String eventId;
  final String eventName;
  final String eventDate;
  final String memberId;
  final int memberNumber;
  final String memberName;
  final AttendanceStatus status;
  final AttendanceType? attendanceType;
  final String vibhag; // 'A' | 'B'
  final String markedBy;
  final DateTime? markedAt;
  final String? updatedBy;
  final DateTime? updatedAt;
  final String? editReason;

  const AttendanceRecord({
    required this.id,
    required this.eventId,
    required this.eventName,
    required this.eventDate,
    required this.memberId,
    required this.memberNumber,
    required this.memberName,
    required this.status,
    this.attendanceType,
    this.vibhag = 'A',
    required this.markedBy,
    this.markedAt,
    this.updatedBy,
    this.updatedAt,
    this.editReason,
  });

  factory AttendanceRecord.fromMap(Map<String, dynamic> data) {
    final status = AttendanceStatus.fromString(data['status'] as String?);
    final rawVibhag = (data['vibhag'] as String? ?? 'A').toUpperCase();
    return AttendanceRecord(
      id: data['id'] as String? ?? '',
      eventId: data['event_id'] as String? ?? '',
      eventName: data['event_name'] as String? ?? '',
      eventDate: data['event_date'] as String? ?? '',
      memberId: data['member_id'] as String? ?? '',
      memberNumber: (data['member_number'] as num?)?.toInt() ?? 0,
      memberName: data['member_name'] as String? ?? '',
      status: status,
      attendanceType: status == AttendanceStatus.present
          ? AttendanceType.fromString(data['attendance_type'] as String?)
          : null,
      vibhag: rawVibhag == 'B' ? 'B' : 'A',
      markedBy: data['marked_by'] as String? ?? '',
      markedAt: data['marked_at'] != null
          ? DateTime.tryParse(data['marked_at'].toString())
          : null,
      updatedBy: data['updated_by'] as String?,
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
      editReason: data['edit_reason'] as String?,
    );
  }
}
