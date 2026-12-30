import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/member_model.dart';

final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository();
});

final membersStreamProvider = StreamProvider<List<Member>>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) return Stream.value([]);
  return ref.watch(memberRepositoryProvider).watchMembers();
});

class MemberRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<Member>> watchMembers() {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return resilientRealtimeStream(
      () => _client
          .from('members')
          .stream(primaryKey: ['id'])
          .order('member_number', ascending: true)
          .map((rows) => rows.map(Member.fromMap).toList()),
      restFallback: () async {
        try {
          await _client.rpc('sync_member_app_statuses');
        } catch (_) {}
        final rows = await SupabaseConfig.runWithAuthRetry(
          () => _client
              .from('members')
              .select()
              .order('member_number', ascending: true),
        );
        return (rows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(Member.fromMap)
            .toList();
      },
    );
  }

  String normalizeMobile(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  Future<String?> uploadProfilePhoto({
    required String memberId,
    required Uint8List bytes,
  }) async {
    final path = '$memberId/profile.jpg';
    await _client.storage.from('member-photos').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return _client.storage.from('member-photos').getPublicUrl(path);
  }

  Future<String> createMember({
    required String fullName,
    required String mobileNumber,
    required String email,
    required String initialPassword,
    String? notes,
    String? address,
    String? dateOfBirth,
    String? gender,
    String vibhag = 'A',
    Uint8List? photoBytes,
  }) async {
    final normalizedMobile = normalizeMobile(mobileNumber);
    final normalizedEmail = email.trim().toLowerCase();

    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'createMemberAccount',
        'fullName': fullName.trim(),
        'mobileNumber': normalizedMobile,
        'email': normalizedEmail,
        'initialPassword': initialPassword,
        'notes': notes?.trim() ?? '',
        'address': address?.trim() ?? '',
        'dateOfBirth': dateOfBirth?.trim() ?? '',
        'gender': gender?.trim() ?? '',
        'vibhag': vibhag == 'B' ? 'B' : 'A',
      },
    );

    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
    final memberId = data['memberId'] as String;

    if (photoBytes != null) {
      final url = await uploadProfilePhoto(memberId: memberId, bytes: photoBytes);
      if (url != null) {
        await _client.from('members').update({
          'photo_url': url,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', memberId);
      }
    }

    return memberId;
  }

  Future<void> updateMember({
    required Member existing,
    required String fullName,
    required String mobileNumber,
    required String email,
    String? notes,
    String? address,
    String? dateOfBirth,
    String? gender,
    String? vibhag,
    Uint8List? newPhotoBytes,
  }) async {
    final normalizedMobile = normalizeMobile(mobileNumber);
    final normalizedEmail = email.trim().toLowerCase();

    String? photoUrl = existing.photoUrl;
    if (newPhotoBytes != null) {
      photoUrl = await uploadProfilePhoto(
        memberId: existing.id,
        bytes: newPhotoBytes,
      );
    }

    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'updateMemberDetails',
        'memberId': existing.id,
        'fullName': fullName.trim(),
        'mobileNumber': normalizedMobile,
        'email': normalizedEmail,
        'notes': notes?.trim() ?? '',
        'address': address?.trim() ?? '',
        'dateOfBirth': dateOfBirth?.trim() ?? '',
        'gender': gender?.trim() ?? '',
        'vibhag': (vibhag ?? existing.vibhag) == 'B' ? 'B' : 'A',
        'photoUrl': photoUrl ?? '',
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
  }

  Future<void> toggleMemberStatus({
    required String memberId,
    required String newStatus,
  }) async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'toggleMemberStatus',
        'memberId': memberId,
        'status': newStatus,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
  }

  Future<void> deleteMemberPermanently({required String memberId}) async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'deleteMemberPermanently',
        'memberId': memberId,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
  }

  Future<void> promoteToCoAdmin({required String memberId}) async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'promoteMemberToCoAdmin',
        'memberId': memberId,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
  }

  Future<void> setMemberTempPassword({
    required String memberId,
    required String newPassword,
  }) async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'setMemberTempPassword',
        'memberId': memberId,
        'newPassword': newPassword,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
  }

  Future<Map<String, dynamic>> resetAllMembersPasswordToMobileLast6() async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'resetAllMembersPasswordToMobileLast6',
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
    return data;
  }

  Future<ExcelImportSummary> importMembersBatch({
    required List<ExcelImportRow> rows,
    required String defaultPassword,
    String vibhag = 'A',
  }) async {
    final validRows = rows
        .where((r) => r.status == ImportRowStatus.valid)
        .map((r) => {
              'fullName': r.fullName.trim(),
              'mobileNumber': normalizeMobile(r.mobileNumber),
              'email': r.email.trim().toLowerCase(),
              'notes': r.notes.trim(),
              'address': r.address.trim(),
              'dateOfBirth': r.dateOfBirth.trim(),
              'photoUrl': r.photoUrl.trim(),
            })
        .toList();

    int imported = 0;
    var errors = <String>[];
    if (validRows.isNotEmpty) {
      final res = await _client.functions.invoke(
        'admin-users',
        body: {
          'action': 'importMembersBatch',
          'rows': validRows,
          'defaultPassword': defaultPassword,
          'vibhag': vibhag == 'B' ? 'B' : 'A',
        },
      );
      final data = res.data as Map<String, dynamic>;
      if (data['error'] != null) {
        throw Exception(data['error'].toString());
      }
      imported = (data['importedCount'] as num?)?.toInt() ?? 0;
      if (data['errors'] is List) {
        errors = (data['errors'] as List).map((e) => e.toString()).toList();
      }
    }

    return ExcelImportSummary(
      imported: imported,
      skipped: rows.where((r) => r.status == ImportRowStatus.skipped).length,
      duplicate: rows.where((r) => r.status == ImportRowStatus.duplicate).length,
      invalid: rows.where((r) => r.status == ImportRowStatus.invalid).length,
      errors: errors,
    );
  }

  Future<Map<String, dynamic>> syncExistingMembersFromExcel({
    required List<ExcelImportRow> rows,
  }) async {
    final payloadRows = rows
        .where((r) =>
            !r.isSkipped &&
            r.validationError == null &&
            normalizeMobile(r.mobileNumber).length >= 10 &&
            r.fullName.trim().isNotEmpty)
        .map((r) => {
              'fullName': r.fullName.trim(),
              'mobileNumber': normalizeMobile(r.mobileNumber),
              'notes': r.notes.trim(),
              'address': r.address.trim(),
              'dateOfBirth': r.dateOfBirth.trim(),
              'photoUrl': r.photoUrl.trim(),
            })
        .toList();

    if (payloadRows.isEmpty) {
      return {'updatedCount': 0, 'notFoundCount': 0, 'errors': <String>[]};
    }

    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'syncMembersFromExcel',
        'rows': payloadRows,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }
    return data;
  }

  Future<bool> openDialer(String mobileNumber) async {
    final normalized = normalizeMobile(mobileNumber);
    final uri = Uri(scheme: 'tel', path: normalized);
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri);
    }
    return false;
  }
}
