import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricLockService {
  BiometricLockService._();

  static const String _kPrefKey = 'main_admin_biometric_lock_enabled';
  static const MethodChannel _channel = MethodChannel('mandal/device_settings');

  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kPrefKey) ?? false;
  }

  static Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPrefKey, enabled);
  }

  static Future<bool> authenticate({required bool isGu}) async {
    if (kIsWeb) return true;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'authenticateBiometric',
        {
          'title': isGu ? 'મુખ્ય એડમિન સુરક્ષા લોક' : 'Main Admin App Lock',
          'subtitle': isGu
              ? 'આગળ વધવા ફિંગરપ્રિન્ટ, Face ID અથવા PIN વાપરો'
              : 'Unlock with Fingerprint, Face ID, or PIN',
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
