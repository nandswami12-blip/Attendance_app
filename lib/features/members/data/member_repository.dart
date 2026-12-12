import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../domain/member_model.dart';

final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository();
});

final membersStreamProvider = StreamProvider<List<Member>>((ref) {
  return ref.watch(memberRepositoryProvider).watchMembers();
});

class MemberRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<Member>> watchMembers() {
    if (!SupabaseConfig.isConfigured) return Stream.value([]);
    return _client
        .from('members')
        .stream(primaryKey: ['id'])
        .order('member_number', ascending: true)
        .map((rows) => rows.map(Member.fromMap).toList());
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

  Future<ExcelImportSummary> importMembersBatch({
    required List<ExcelImportRow> rows,
    required String defaultPassword,
  }) async {
    final validRows = rows
        .where((r) => r.status == ImportRowStatus.valid)
        .map((r) => {
              'fullName': r.fullName.trim(),
              'mobileNumber': normalizeMobile(r.mobileNumber),
              'email': r.email.trim().toLowerCase(),
              'notes': r.notes.trim(),
            })
        .toList();

    int imported = 0;
    if (validRows.isNotEmpty) {
      final res = await _client.functions.invoke(
        'admin-users',
        body: {
          'action': 'importMembersBatch',
          'rows': validRows,
          'defaultPassword': defaultPassword,
        },
      );
      final data = res.data as Map<String, dynamic>;
      imported = (data['importedCount'] as num?)?.toInt() ?? 0;
    }

    return ExcelImportSummary(
      imported: imported,
      skipped: rows.where((r) => r.status == ImportRowStatus.skipped).length,
      duplicate: rows.where((r) => r.status == ImportRowStatus.duplicate).length,
      invalid: rows.where((r) => r.status == ImportRowStatus.invalid).length,
    );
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
