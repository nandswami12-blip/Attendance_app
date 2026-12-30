import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/models/app_user.dart';
import '../../notifications/data/push_notification_service.dart';

class AppAuthException implements Exception {
  final String code;
  final String message;
  const AppAuthException(this.code, this.message);
}

class AuthRepository {
  static const String _kLoginTimestampKey = 'session_login_timestamp_ms';
  static const String _kDeviceIdKey = 'app_device_id';
  static const Duration sessionDuration = Duration(days: 7);
  static bool isPerformingInlineOtpReset = false;

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_kDeviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final generated =
        bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await prefs.setString(_kDeviceIdKey, generated);
    return generated;
  }

  Future<bool> isCurrentMainAdminDeviceValid() async {
    if (!SupabaseConfig.isConfigured || _client.auth.currentUser == null) {
      return true;
    }
    try {
      final deviceId = await getOrCreateDeviceId();
      final res = await SupabaseConfig.runWithAuthRetry(
        () => _client.rpc(
          'check_main_admin_device_lock',
          params: {'p_device_id': deviceId},
        ),
      );
      if (res is Map && res['allowed'] == false) {
        return false;
      }
      return true;
    } catch (_) {
      // Do not falsely lock out on transient network errors
      return true;
    }
  }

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
    if (digits.length > 10) {
      digits = digits.substring(digits.length - 10);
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
    String emailToUse = trimmed.toLowerCase();

    if (!trimmed.contains('@') && normalizeMobile(trimmed).length < 10) {
      throw const AppAuthException(
        'invalid-identifier',
        'Invalid mobile number',
      );
    }

    bool resolvedViaUnifiedRpc = false;
    try {
      final accountRes = await _client.rpc(
        'resolve_login_account',
        params: {'p_identifier': trimmed},
      );
      if (accountRes is Map) {
        resolvedViaUnifiedRpc = true;
        final found = accountRes['found'] == true;
        if (!found) {
          await _logSecurityEvent(
            eventType: 'login_failed',
            identifier: trimmed,
            reason: 'account_not_found',
          );
          throw const AppAuthException(
            'user-not-found',
            'આ મોબાઈલ નંબર અથવા ઈમેઈલ સાથે કોઈ એકાઉન્ટ મળ્યું નથી (Account not found)',
          );
        }
        if (accountRes['active'] != true) {
          throw const AppAuthException(
            'account-inactive',
            'Account is inactive',
          );
        }
        final resolvedEmail =
            (accountRes['email'] as String? ?? '').trim().toLowerCase();
        if (resolvedEmail.isEmpty) {
          throw const AppAuthException('user-not-found', 'Account not found');
        }
        emailToUse = resolvedEmail;
      }
    } on AppAuthException {
      rethrow;
    } catch (_) {
      // Fallback for databases where migration 021 hasn't been applied yet
    }

    if (!resolvedViaUnifiedRpc && !trimmed.contains('@')) {
      final normalizedMobile = normalizeMobile(trimmed);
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
        throw const AppAuthException(
          'user-not-found',
          'આ મોબાઈલ નંબર સાથે કોઈ સક્રિય એકાઉન્ટ મળ્યું નથી (Account not found)',
        );
      }
      emailToUse = resolved.toString().trim().toLowerCase();
    }

    try {
      AuthResponse res;
      try {
        res = await _client.auth.signInWithPassword(
          email: emailToUse,
          password: password,
        );
      } on AuthException {
        final trimmedPass = password.trim();
        if (trimmedPass.isNotEmpty && trimmedPass != password) {
          res = await _client.auth.signInWithPassword(
            email: emailToUse,
            password: trimmedPass,
          );
        } else {
          rethrow;
        }
      }
      final uid = res.user?.id;
      if (uid == null) {
        throw const AppAuthException('unknown', 'Authentication failed');
      }
      final accessToken = res.session?.accessToken;
      if (accessToken != null && accessToken.isNotEmpty) {
        _client.realtime.setAuth(accessToken);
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

      if (appUser.isMainAdmin) {
        final deviceId = await getOrCreateDeviceId();
        try {
          final lockRes = await _client.rpc(
            'check_main_admin_device_lock',
            params: {'p_device_id': deviceId},
          );
          if (lockRes is Map && lockRes['allowed'] == false) {
            final adminEmail =
                (lockRes['email'] as String? ?? emailToUse).trim().toLowerCase();
            await _client.auth.signOut();
            await _client.auth.signInWithOtp(
              email: adminEmail,
              shouldCreateUser: false,
            );
            throw AppAuthException('main-admin-otp-required', adminEmail);
          }
        } on AppAuthException {
          rethrow;
        } catch (_) {
          // If migration 043 is not applied yet, allow login smoothly
        }
      }

      await saveSessionTimestamp();
      try {
        await _client.rpc(
          'mark_member_app_installed',
          params: {'p_platform': 'android'},
        );
      } catch (_) {}
      return appUser;
    } on AuthException catch (e) {
      await _logSecurityEvent(
        eventType: 'login_failed',
        identifier: emailToUse,
        reason: e.message,
      );
      final lower = e.message.toLowerCase();
      if (lower.contains('invalid login credentials') ||
          lower.contains('invalid_credentials')) {
        throw const AppAuthException(
          'wrong-password',
          'પાસવર્ડ ખોટો છે (Wrong password). મોબાઈલના છેલ્લા 6 અંક અથવા સેટ કરેલો પાસવર્ડ નાખો, અથવા નીચે "પાસવર્ડ ભૂલી ગયા છો?" વાપરો.',
        );
      }
      if (lower.contains('email not confirmed')) {
        throw const AppAuthException(
          'email-not-confirmed',
          'એકાઉન્ટ ઈમેઈલ વેરિફાઈ નથી. કૃપા કરીને Main Admin ને જાણ કરો.',
        );
      }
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

  static const String authRedirectUrl =
      'io.supabase.nandkishormandal://login-callback';

  String maskEmail(String email) {
    final trimmed = email.trim();
    final parts = trimmed.split('@');
    if (parts.length != 2) return trimmed;
    final name = parts[0];
    final domain = parts[1];
    final visible = name.length <= 2 ? name : '${name.substring(0, 2)}***';
    return '$visible@$domain';
  }

  bool _isSyntheticEmail(String email) {
    final lower = email.trim().toLowerCase();
    return lower.endsWith('@loyadham.app') ||
        lower.endsWith('@mandal.local') ||
        lower.endsWith('@nandkishor.local') ||
        lower.endsWith('.local');
  }

  Future<({String resolvedEmail, String maskedEmail})>
      sendPasswordResetForIdentifier(String identifier) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }

    final raw = identifier.trim();
    if (raw.isEmpty) {
      throw const AppAuthException('invalid-input', 'Enter mobile or email');
    }

    String emailToUse = raw.toLowerCase();
    if (!raw.contains('@')) {
      final normalizedMobile = normalizeMobile(raw);
      if (normalizedMobile.length < 10) {
        throw const AppAuthException(
          'invalid-email',
          'માન્ય રજિસ્ટર્ડ ઈમેઈલ લખો (Enter valid registered email)',
        );
      }
      final resolved = await _client.rpc(
        'resolve_login_email',
        params: {'p_mobile': normalizedMobile},
      );
      if (resolved == null || resolved.toString().trim().isEmpty) {
        throw const AppAuthException(
          'user-not-found',
          'આ એકાઉન્ટ મળ્યું નથી (Account not found)',
        );
      }
      emailToUse = resolved.toString().trim().toLowerCase();
    } else {
      final resolvedAcc = await _client.rpc(
        'resolve_login_account',
        params: {'p_identifier': emailToUse},
      );
      if (resolvedAcc is Map) {
        if (resolvedAcc['found'] != true) {
          throw const AppAuthException(
            'no-real-email',
            'આ ઈમેઈલ સાથે કોઈ એકાઉન્ટ મળ્યું નથી. કૃપા કરીને મુખ્ય એડમિનનો સંપર્ક કરીને તમારો Gmail એડ કરાવો.',
          );
        }
        final resolvedEmail = resolvedAcc['email']?.toString().trim() ?? '';
        if (resolvedEmail.isNotEmpty) {
          emailToUse = resolvedEmail.toLowerCase();
        }
      }
    }

    if (_isSyntheticEmail(emailToUse)) {
      throw const AppAuthException(
        'no-real-email',
        'તમારા એકાઉન્ટમાં ઈમેઈલ એડ કરેલ નથી. કૃપા કરીને મુખ્ય એડમિનનો સંપર્ક કરીને તમારો અસલ Gmail એડ કરાવો અથવા નીચેથી રિસેટ વિનંતી મોકલો.',
      );
    }

    try {
      await _client.auth.resetPasswordForEmail(emailToUse);
      await _logSecurityEvent(
        eventType: 'password_reset_requested',
        identifier: emailToUse,
        reason: 'user_or_admin_request',
      );
      return (
        resolvedEmail: emailToUse,
        maskedEmail: maskEmail(emailToUse),
      );
    } on AuthException catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('rate limit') || lower.contains('too many')) {
        throw const AppAuthException(
          'rate-limited',
          'થોડા સમય પછી ફરી પ્રયાસ કરો અથવા નીચેથી Main Admin ને વિનંતી મોકલો.',
        );
      }
      throw AppAuthException('reset-failed', e.message);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await sendPasswordResetForIdentifier(email);
  }

  Future<Map<String, String>> fetchMainAdminContact() async {
    if (!SupabaseConfig.isConfigured) {
      return const {'name': 'Main Admin', 'mobile_number': ''};
    }
    try {
      final res = await _client.rpc('get_main_admin_contact');
      if (res is Map) {
        return {
          'name': res['name']?.toString() ?? 'Main Admin',
          'mobile_number': res['mobile_number']?.toString() ?? '',
        };
      }
    } catch (_) {}
    return const {'name': 'Main Admin', 'mobile_number': ''};
  }

  Future<Map<String, dynamic>> requestAdminPasswordReset(
      String identifier) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }
    final res = await _client.rpc(
      'request_admin_password_reset',
      params: {'p_identifier': identifier.trim()},
    );
    if (res is Map) {
      return Map<String, dynamic>.from(res);
    }
    return const {'found': false};
  }

  Future<void> changeOwnPassword(String newPassword) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }
    try {
      await _client.auth.updateUser(
        UserAttributes(password: newPassword.trim()),
      );
    } on AuthException catch (e) {
      throw AppAuthException('change-password-failed', e.message);
    }
  }

  Future<void> verifyRecoveryOtpAndResetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException('not-configured', 'Supabase not configured');
    }
    isPerformingInlineOtpReset = true;
    try {
      await _client.auth.verifyOTP(
        email: email.trim().toLowerCase(),
        token: token.trim(),
        type: OtpType.recovery,
      );
      await _client.auth.updateUser(
        UserAttributes(password: newPassword.trim()),
      );
      await _client.auth.signOut();
    } on AuthException catch (e) {
      throw AppAuthException('otp-reset-failed', e.message);
    } finally {
      isPerformingInlineOtpReset = false;
    }
  }

  Future<AppUser> verifyMainAdminDeviceOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final res = await _client.auth.verifyOTP(
        email: email.trim().toLowerCase(),
        token: otp.trim(),
        type: OtpType.email,
      );
      final uid = res.user?.id;
      if (uid == null) {
        throw const AppAuthException('otp-invalid', 'Invalid OTP code');
      }
      final accessToken = res.session?.accessToken;
      if (accessToken != null && accessToken.isNotEmpty) {
        _client.realtime.setAuth(accessToken);
      }
      final deviceId = await getOrCreateDeviceId();
      await _client.rpc(
        'claim_main_admin_device_after_otp',
        params: {'p_device_id': deviceId},
      );
      final appUser = await fetchAppUser(uid);
      if (appUser == null || !appUser.isActive) {
        await _client.auth.signOut();
        throw const AppAuthException('account-inactive', 'Account is inactive');
      }
      await saveSessionTimestamp();
      try {
        await _client.rpc(
          'mark_member_app_installed',
          params: {'p_platform': 'android'},
        );
      } catch (_) {}
      return appUser;
    } on AuthException catch (e) {
      throw AppAuthException('otp-invalid', e.message);
    }
  }

  Future<void> signOut() async {
    try {
      if (SupabaseConfig.isConfigured && _client.auth.currentUser != null) {
        final deviceId = await getOrCreateDeviceId();
        try {
          await SupabaseConfig.runWithAuthRetry(
            () => _client.rpc(
              'release_main_admin_device_lock',
              params: {'p_device_id': deviceId},
            ),
          );
        } catch (_) {}
        await SupabaseConfig.runWithAuthRetry(
          () => _client.rpc('mark_member_logged_out'),
        );
      }
    } catch (_) {}
    await PushNotificationService.instance.removeCurrentTokenOnLogout();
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
