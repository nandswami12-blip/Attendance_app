enum EventStatus {
  planned('planned'),
  completed('completed'),
  cancelled('cancelled');

  final String value;
  const EventStatus(this.value);

  static EventStatus fromString(String? raw) {
    switch (raw) {
      case 'completed':
        return EventStatus.completed;
      case 'cancelled':
        return EventStatus.cancelled;
      case 'planned':
      default:
        return EventStatus.planned;
    }
  }
}

enum EventAttendanceStatus {
  notStarted('not_started'),
  inProgress('in_progress'),
  completed('completed');

  final String value;
  const EventAttendanceStatus(this.value);

  static EventAttendanceStatus fromString(String? raw) {
    switch (raw) {
      case 'in_progress':
        return EventAttendanceStatus.inProgress;
      case 'completed':
        return EventAttendanceStatus.completed;
      case 'not_started':
      default:
        return EventAttendanceStatus.notStarted;
    }
  }
}

class MandalEvent {
  final String id;
  final String name;
  final String date;
  final String time;
  final String venue;
  final String description;
  final EventStatus status;
  final EventAttendanceStatus attendanceStatus;
  final String vibhag; // 'A' | 'B'
  final String bannerUrl;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const MandalEvent({
    required this.id,
    required this.name,
    required this.date,
    required this.time,
    required this.venue,
    required this.description,
    required this.status,
    required this.attendanceStatus,
    this.vibhag = 'A',
    this.bannerUrl = '',
    required this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  String? get displayBannerUrl =>
      bannerUrl.trim().isNotEmpty ? bannerUrl.trim() : null;

  factory MandalEvent.fromMap(Map<String, dynamic> data) {
    final rawVibhag = (data['vibhag'] as String? ?? 'A').toUpperCase();
    return MandalEvent(
      id: data['id'] as String? ?? '',
      name: data['name'] as String? ?? '',
      date: data['event_date'] as String? ?? '',
      time: data['event_time'] as String? ?? '',
      venue: data['venue'] as String? ?? '',
      description: data['description'] as String? ?? '',
      status: EventStatus.fromString(data['status'] as String?),
      attendanceStatus: EventAttendanceStatus.fromString(
        data['attendance_status'] as String?,
      ),
      vibhag: rawVibhag == 'B' ? 'B' : 'A',
      bannerUrl: data['banner_url'] as String? ?? '',
      createdBy: data['created_by'] as String? ?? '',
      createdAt: data['created_at'] != null
          ? DateTime.tryParse(data['created_at'].toString())
          : null,
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
    );
  }
}
