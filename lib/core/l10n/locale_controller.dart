import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

const String _kLanguagePrefKey = 'selected_language_code';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden in main.dart');
});

class LocaleController extends Notifier<Locale> {
  @override
  Locale build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedCode = prefs.getString(_kLanguagePrefKey);
    if (savedCode == 'gu') {
      return const Locale('gu');
    }
    return const Locale('en');
  }

  Future<void> setLocale(Locale locale) async {
    if (locale.languageCode != 'en' && locale.languageCode != 'gu') return;
    state = locale;

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_kLanguagePrefKey, locale.languageCode);

    if (!SupabaseConfig.isConfigured) return;
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        await Supabase.instance.client.from('user_settings').upsert({
          'user_id': uid,
          'language_code': locale.languageCode,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {
      // Local preference is already persisted
    }
  }

  Future<void> syncFromRemote(String uid) async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      final row = await Supabase.instance.client
          .from('user_settings')
          .select('language_code')
          .eq('user_id', uid)
          .maybeSingle();
      final code = row?['language_code'] as String?;
      if (code == 'en' || code == 'gu') {
        state = Locale(code!);
        final prefs = ref.read(sharedPreferencesProvider);
        await prefs.setString(_kLanguagePrefKey, code);
      }
    } catch (_) {
      // Keep local preference if offline
    }
  }
}

final localeControllerProvider =
    NotifierProvider<LocaleController, Locale>(LocaleController.new);
