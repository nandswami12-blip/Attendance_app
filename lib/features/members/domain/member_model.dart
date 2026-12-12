class Member {
  final String id;
  final String? uid;
  final int memberNumber;
  final String fullName;
  final String mobileNumber;
  final String email;
  final String? photoUrl;
  final String? notes;
  final String? address;
  final String? dateOfBirth;
  final String? gender;
  final String? joinDate;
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
    this.notes,
    this.address,
    this.dateOfBirth,
    this.gender,
    this.joinDate,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  bool get isActive => status == 'active';

  factory Member.fromMap(Map<String, dynamic> data) {
    return Member(
      id: data['id'] as String? ?? '',
      uid: data['uid'] as String?,
      memberNumber: (data['member_number'] as num?)?.toInt() ?? 0,
      fullName: data['full_name'] as String? ?? '',
      mobileNumber: data['mobile_number'] as String? ?? '',
      email: data['email'] as String? ?? '',
      photoUrl: data['photo_url'] as String?,
      notes: data['notes'] as String?,
      address: data['address'] as String?,
      dateOfBirth: data['date_of_birth'] as String?,
      gender: data['gender'] as String?,
      joinDate: data['join_date'] as String?,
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
  bool isSkipped;
  String? validationError;
  bool isDuplicate;

  ExcelImportRow({
    required this.rowIndex,
    required this.fullName,
    required this.mobileNumber,
    required this.email,
    this.notes = '',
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

  const ExcelImportSummary({
    required this.imported,
    required this.skipped,
    required this.duplicate,
    required this.invalid,
  });
}
