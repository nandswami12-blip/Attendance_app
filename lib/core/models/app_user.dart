enum UserRole {
  mainAdmin('main_admin'),
  coAdmin('co_admin'),
  member('member');

  final String value;
  const UserRole(this.value);

  static UserRole fromString(String? raw) {
    switch (raw) {
      case 'main_admin':
        return UserRole.mainAdmin;
      case 'co_admin':
        return UserRole.coAdmin;
      case 'member':
      default:
        return UserRole.member;
    }
  }
}

class CoAdminPermissions {
  final bool canAddMember;
  final bool canEditMember;
  final bool canToggleMemberStatus;
  final bool canCreateEvent;
  final bool canEditEvent;
  final bool canCancelEvent;
  final bool canTakeAttendance;
  final bool canViewReports;
  final bool canPrepareReminders;

  /// Enforced by PRD: Co-Admin can NEVER edit past attendance.
  bool get canEditPastAttendance => false;

  const CoAdminPermissions({
    this.canAddMember = true,
    this.canEditMember = false,
    this.canToggleMemberStatus = false,
    this.canCreateEvent = false,
    this.canEditEvent = false,
    this.canCancelEvent = false,
    this.canTakeAttendance = true,
    this.canViewReports = false,
    this.canPrepareReminders = false,
  });

  factory CoAdminPermissions.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CoAdminPermissions();
    return CoAdminPermissions(
      canAddMember:
          (map['can_add_member'] ?? map['canAddMember']) as bool? ?? true,
      canEditMember:
          (map['can_edit_member'] ?? map['canEditMember']) as bool? ?? false,
      canToggleMemberStatus: (map['can_toggle_member_status'] ??
              map['canToggleMemberStatus']) as bool? ??
          false,
      canCreateEvent:
          (map['can_create_event'] ?? map['canCreateEvent']) as bool? ?? false,
      canEditEvent:
          (map['can_edit_event'] ?? map['canEditEvent']) as bool? ?? false,
      canCancelEvent:
          (map['can_cancel_event'] ?? map['canCancelEvent']) as bool? ?? false,
      canTakeAttendance:
          (map['can_take_attendance'] ?? map['canTakeAttendance']) as bool? ??
              true,
      canViewReports:
          (map['can_view_reports'] ?? map['canViewReports']) as bool? ?? false,
      canPrepareReminders: (map['can_prepare_reminders'] ??
              map['canPrepareReminders']) as bool? ??
          false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'can_add_member': canAddMember,
      'can_edit_member': canEditMember,
      'can_toggle_member_status': canToggleMemberStatus,
      'can_create_event': canCreateEvent,
      'can_edit_event': canEditEvent,
      'can_cancel_event': canCancelEvent,
      'can_take_attendance': canTakeAttendance,
      'can_view_reports': canViewReports,
      'can_prepare_reminders': canPrepareReminders,
    };
  }

  CoAdminPermissions copyWith({
    bool? canAddMember,
    bool? canEditMember,
    bool? canToggleMemberStatus,
    bool? canCreateEvent,
    bool? canEditEvent,
    bool? canCancelEvent,
    bool? canTakeAttendance,
    bool? canViewReports,
    bool? canPrepareReminders,
  }) {
    return CoAdminPermissions(
      canAddMember: canAddMember ?? this.canAddMember,
      canEditMember: canEditMember ?? this.canEditMember,
      canToggleMemberStatus:
          canToggleMemberStatus ?? this.canToggleMemberStatus,
      canCreateEvent: canCreateEvent ?? this.canCreateEvent,
      canEditEvent: canEditEvent ?? this.canEditEvent,
      canCancelEvent: canCancelEvent ?? this.canCancelEvent,
      canTakeAttendance: canTakeAttendance ?? this.canTakeAttendance,
      canViewReports: canViewReports ?? this.canViewReports,
      canPrepareReminders: canPrepareReminders ?? this.canPrepareReminders,
    );
  }
}

class AppUser {
  final String uid;
  final UserRole role;
  final String? memberId;
  final String name;
  final String mobileNumber;
  final String email;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final CoAdminPermissions? permissions;

  const AppUser({
    required this.uid,
    required this.role,
    this.memberId,
    required this.name,
    required this.mobileNumber,
    required this.email,
    required this.status,
    this.createdAt,
    this.updatedAt,
    this.permissions,
  });

  bool get isActive => status == 'active';
  bool get isMainAdmin => role == UserRole.mainAdmin;
  bool get isCoAdmin => role == UserRole.coAdmin;
  bool get isMember => role == UserRole.member;

  factory AppUser.fromMap(
    Map<String, dynamic> data, {
    CoAdminPermissions? permissions,
  }) {
    return AppUser(
      uid: data['id'] as String? ?? '',
      role: UserRole.fromString(data['role'] as String?),
      memberId: data['member_id'] as String?,
      name: data['name'] as String? ?? '',
      mobileNumber: data['mobile_number'] as String? ?? '',
      email: data['email'] as String? ?? '',
      status: data['status'] as String? ?? 'active',
      createdAt: data['created_at'] != null
          ? DateTime.tryParse(data['created_at'].toString())
          : null,
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
      permissions: permissions,
    );
  }
}
