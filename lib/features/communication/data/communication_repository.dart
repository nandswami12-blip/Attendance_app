import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../domain/communication_models.dart';

final communicationRepositoryProvider = Provider<CommunicationRepository>((ref) {
  return CommunicationRepository();
});

final allConsentsStreamProvider =
    StreamProvider<Map<String, WhatsAppConsent>>((ref) {
  return ref.watch(communicationRepositoryProvider).watchAllConsents();
});

final memberConsentStreamProvider =
    StreamProvider.family<WhatsAppConsent?, String>((ref, memberId) {
  return ref
      .watch(communicationRepositoryProvider)
      .watchMemberConsent(memberId);
});

class CommunicationRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<Map<String, WhatsAppConsent>> watchAllConsents() {
    if (!SupabaseConfig.isConfigured) return Stream.value({});
    return _client
        .from('whatsapp_consent')
        .stream(primaryKey: ['member_id'])
        .map((rows) {
          return {
            for (final r in rows)
              r['member_id'] as String: WhatsAppConsent.fromMap(r),
          };
        });
  }

  Stream<WhatsAppConsent?> watchMemberConsent(String memberId) {
    if (!SupabaseConfig.isConfigured) return Stream.value(null);
    return _client
        .from('whatsapp_consent')
        .stream(primaryKey: ['member_id'])
        .eq('member_id', memberId)
        .map((rows) =>
            rows.isNotEmpty ? WhatsAppConsent.fromMap(rows.first) : null);
  }

  Future<void> updateConsent({
    required String memberId,
    required bool hasConsented,
    required ConsentMethod method,
  }) async {
    final uid = _client.auth.currentUser?.id ?? '';
    await _client.from('whatsapp_consent').upsert({
      'member_id': memberId,
      'has_consented': hasConsented,
      'method': hasConsented ? method.value : ConsentMethod.withdrawn.value,
      'consented_at': DateTime.now().toIso8601String(),
      'updated_by': uid,
    });
  }

  Future<bool> openWhatsAppForMember({
    required String mobileNumber,
    required String message,
  }) async {
    var digits = mobileNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10) {
      digits = '91$digits';
    }
    final encoded = Uri.encodeComponent(message);
    final uri = Uri.parse('https://wa.me/$digits?text=$encoded');
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  Future<void> logReminderAttempt({
    required String eventId,
    required ReminderTemplateType templateType,
    required int targetCount,
    required int openedCount,
  }) async {
    final uid = _client.auth.currentUser?.id ?? '';
    await _client.from('reminder_logs').insert({
      'event_id': eventId,
      'template_type': templateType.name,
      'target_count': targetCount,
      'opened_count': openedCount,
      'status': openedCount > 0 ? 'whatsapp_opened' : 'pending_to_send',
      'created_by': uid,
    });
  }
}
