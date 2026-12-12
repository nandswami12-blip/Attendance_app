import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/models/app_user.dart';

class AppAuthException implements Exception {
  final String code;
  final String message;
  const AppAuthException(this.code, this.message);
}

class AuthRepository {
  static const String _kLoginTimestampKey = 'session_login_timestamp_ms';
  static const Duration sessionDuration = Duration(days: 7);

  SupabaseClient get _client => Supabase.instance.client;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  User? get currentSupabaseUser =>
      SupabaseConfig.isConfigured ? _client.auth.currentUser : null;

  Future<void> saveSessionTimestamp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _kLoginTimestampKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<bool> isSessionExpired() async {
    // Stay logged in until the user explicitly logs out
    return false;
  }

  Future<void> clearSessionTimestamp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kLoginTimestampKey);
  }

  Future<DateTime?> getSessionExpiryDate() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt(_kLoginTimestampKey);
    if (ts == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ts).add(sessionDuration);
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

  Future<AppUser> signInWithIdentifier({
    required String identifier,
    required String password,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }

    final trimmed = identifier.trim();
    String emailToUse = trimmed;

    if (!trimmed.contains('@')) {
      final normalizedMobile = normalizeMobile(trimmed);
      if (normalizedMobile.length < 10) {
        throw const AppAuthException(
          'invalid-identifier',
          'Invalid mobile number',
        );
      }

      final resolved = await _client.rpc(
        'resolve_login_email',
        params: {'p_mobile': normalizedMobile},
      );
      if (resolved == null || resolved.toString().isEmpty) {
        await _logSecurityEvent(
          eventType: 'login_failed',
          identifier: normalizedMobile,
          reason: 'mobile_not_found',
        );
        throw const AppAuthException('user-not-found', 'Account not found');
      }
      emailToUse = resolved.toString();
    }

    try {
      final res = await _client.auth.signInWithPassword(
        email: emailToUse,
        password: password,
      );
      final uid = res.user?.id;
      if (uid == null) {
        throw const AppAuthException('unknown', 'Authentication failed');
      }

      final appUser = await fetchAppUser(uid);
      if (appUser == null) {
        await _client.auth.signOut();
        throw const AppAuthException('profile-missing', 'Profile not found');
      }
      if (!appUser.isActive) {
        await _client.auth.signOut();
        throw const AppAuthException('account-inactive', 'Account is inactive');
      }

      await saveSessionTimestamp();
      return appUser;
    } on AuthException catch (e) {
      await _logSecurityEvent(
        eventType: 'login_failed',
        identifier: emailToUse,
        reason: e.message,
      );
      throw AppAuthException('auth-error', e.message);
    }
  }

  Future<AppUser?> fetchAppUser(String uid) async {
    if (!SupabaseConfig.isConfigured) return null;
    final userRow = await _client
        .from('users')
        .select()
        .eq('id', uid)
        .maybeSingle();
    if (userRow == null) return null;

    final role = UserRole.fromString(userRow['role'] as String?);
    CoAdminPermissions? permissions;
    if (role == UserRole.coAdmin) {
      final permRow = await _client
          .from('roles_permissions')
          .select()
          .eq('user_id', uid)
          .maybeSingle();
      permissions = CoAdminPermissions.fromMap(permRow);
    }

    return AppUser.fromMap(userRow, permissions: permissions);
  }

  Future<void> sendPasswordResetEmail(String email) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }
    final trimmed = email.trim();
    await _client.auth.resetPasswordForEmail(trimmed);
    await _logSecurityEvent(
      eventType: 'password_reset_requested',
      identifier: trimmed,
      reason: 'user_or_admin_request',
    );
  }

  Future<void> signOut() async {
    await clearSessionTimestamp();
    if (SupabaseConfig.isConfigured) {
      await _client.auth.signOut();
    }
  }

  Future<void> _logSecurityEvent({
    required String eventType,
    required String identifier,
    required String reason,
  }) async {
    try {
      await _client.rpc('log_security_event', params: {
        'p_action': eventType,
        'p_target_id': identifier,
        'p_reason': reason,
      });
    } catch (_) {
      // Must not block auth flow
    }
  }
}
