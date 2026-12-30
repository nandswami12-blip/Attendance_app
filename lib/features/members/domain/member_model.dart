class Member {
  final String id;
  final String? uid;
  final int memberNumber;
  final String fullName;
  final String mobileNumber;
  final String email;
  final String? photoUrl;
  final String? chatPhotoUrl;
  final bool appInstalled;
  final DateTime? lastAppActiveAt;
  final String? appPlatform;
  final String? notes;
  final String? address;
  final String? dateOfBirth;
  final String? gender;
  final String? joinDate;
  final String vibhag; // 'A' | 'B'
  final String status; // 'active' | 'inactive'
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const Member({
    required this.id,
    this.uid,
    required this.memberNumber,
    required this.fullName,
    required this.mobileNumber,
    required this.email,
    this.photoUrl,
    this.chatPhotoUrl,
    this.appInstalled = false,
    this.lastAppActiveAt,
    this.appPlatform,
    this.notes,
    this.address,
    this.dateOfBirth,
    this.gender,
    this.joinDate,
    this.vibhag = 'A',
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  bool get isActive => status == 'active';
  bool get isLoggedOut =>
      !appInstalled && (appPlatform ?? '').toLowerCase() == 'logged_out';
  bool get isUninstalled =>
      !appInstalled && (appPlatform ?? '').toLowerCase() == 'uninstalled';

  static String? normalizePhotoUrl(String? rawUrl) {
    final raw = rawUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final match = RegExp(
      r'drive\.google\.com/(?:open\?id=|uc\?[^#]*\bid=|file/d/|thumbnail\?id=)([A-Za-z0-9_-]+)',
    ).firstMatch(raw);
    if (match != null) {
      return 'https://drive.google.com/thumbnail?id=${match.group(1)}&sz=w500';
    }
    return raw;
  }

  String? get displayPhotoUrl => normalizePhotoUrl(photoUrl);

  /// Returns custom chat face photo if set, otherwise automatically falls back
  /// to the member's ID profile photo (`photoUrl`).
  String? get displayChatPhotoUrl =>
      normalizePhotoUrl(chatPhotoUrl) ?? displayPhotoUrl;

  bool get hasCustomChatPhoto => normalizePhotoUrl(chatPhotoUrl) != null;

  factory Member.fromMap(Map<String, dynamic> data) {
    return Member(
      id: data['id'] as String? ?? '',
      uid: data['uid'] as String?,
      memberNumber: (data['member_number'] as num?)?.toInt() ?? 0,
      fullName: data['full_name'] as String? ?? '',
      mobileNumber: data['mobile_number'] as String? ?? '',
      email: data['email'] as String? ?? '',
      photoUrl: data['photo_url'] as String?,
      chatPhotoUrl: data['chat_photo_url'] as String?,
      appInstalled: data['app_installed'] as bool? ?? false,
      lastAppActiveAt: data['last_app_active_at'] != null
          ? DateTime.tryParse(data['last_app_active_at'].toString())
          : null,
      appPlatform: data['app_platform'] as String?,
      notes: data['notes'] as String?,
      address: data['address'] as String?,
      dateOfBirth: data['date_of_birth'] as String?,
      gender: data['gender'] as String?,
      joinDate: data['join_date'] as String?,
      vibhag: (data['vibhag'] as String? ?? 'A').toUpperCase() == 'B' ? 'B' : 'A',
      status: data['status'] as String? ?? 'active',
      createdAt: data['created_at'] != null
          ? DateTime.tryParse(data['created_at'].toString())
          : null,
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
    );
  }
}

enum ImportRowStatus { valid, duplicate, invalid, skipped }

class ExcelImportRow {
  final int rowIndex;
  String fullName;
  String mobileNumber;
  String email;
  String notes;
  String address;
  String dateOfBirth;
  String photoUrl;
  bool isSkipped;
  String? validationError;
  bool isDuplicate;

  ExcelImportRow({
    required this.rowIndex,
    required this.fullName,
    required this.mobileNumber,
    required this.email,
    this.notes = '',
    this.address = '',
    this.dateOfBirth = '',
    this.photoUrl = '',
    this.isSkipped = false,
    this.validationError,
    this.isDuplicate = false,
  });

  ImportRowStatus get status {
    if (isSkipped) return ImportRowStatus.skipped;
    if (isDuplicate) return ImportRowStatus.duplicate;
    if (validationError != null) return ImportRowStatus.invalid;
    return ImportRowStatus.valid;
  }
}

class ExcelImportSummary {
  final int imported;
  final int skipped;
  final int duplicate;
  final int invalid;
  final List<String> errors;

  const ExcelImportSummary({
    required this.imported,
    required this.skipped,
    required this.duplicate,
    required this.invalid,
    this.errors = const [],
  });
}
