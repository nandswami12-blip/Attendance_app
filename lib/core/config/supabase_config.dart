import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase project credentials (100% Free Plan - no credit card required).
/// Replace these with your Supabase Project URL and Anon Key from:
/// Supabase Dashboard -> Project Settings -> API
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://hrvjhruffwjpnejbptgm.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_MQuB8fwU6K9akNn5yVioAQ_K3ZRt_gh',
  );

  static bool get isConfigured =>
      !url.contains('YOUR_PROJECT_ID') &&
      !anonKey.contains('YOUR_SUPABASE_ANON_KEY');

  static Future<bool>? _inFlightRefresh;

  /// Ensures the active Supabase JWT is fresh and synced to Realtime.
  /// Uses a single-flight lock so concurrent callers never trigger duplicate
  /// `refreshSession()` calls (which can trip Supabase refresh-token reuse).
  static Future<bool> ensureFreshSession({bool force = false}) async {
    if (!isConfigured) return false;
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final expiresAt = session?.expiresAt;

    if (!force &&
        session != null &&
        expiresAt != null &&
        expiresAt - nowSec >= 90) {
      client.realtime.setAuth(session.accessToken);
      return true;
    }

    if (_inFlightRefresh != null) {
      return await _inFlightRefresh!;
    }

    final future = _performRefresh(client);
    _inFlightRefresh = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    }
  }

  static Future<bool> _performRefresh(SupabaseClient client) async {
    try {
      final refreshed = await client.auth.refreshSession();
      final token = refreshed.session?.accessToken ??
          client.auth.currentSession?.accessToken;
      if (token != null && token.isNotEmpty) {
        client.realtime.setAuth(token);
        return true;
      }
      return client.auth.currentSession != null;
    } catch (_) {
      return client.auth.currentSession != null;
    }
  }

  /// Runs [action] with a fresh JWT and retries once after forcing a session
  /// refresh if PostgREST rejects the call due to an expired/missing token.
  static Future<T> runWithAuthRetry<T>(Future<T> Function() action) async {
    await ensureFreshSession();
    try {
      return await action();
    } catch (e) {
      final msg = e.toString().toLowerCase();
      final isAuthError = msg.contains('unauthorized') ||
          msg.contains('p0001') ||
          msg.contains('jwt') ||
          msg.contains('expired') ||
          msg.contains('42501');
      if (!isAuthError) rethrow;
      await ensureFreshSession(force: true);
      return await action();
    }
  }
}

/// Wraps a Supabase `.stream(...)` so expired JWT / channel errors trigger a
/// session refresh + Realtime auth sync and resubscribe instead of getting stuck.
Stream<T> resilientRealtimeStream<T>(
  Stream<T> Function() createStream, {
  Future<T> Function()? restFallback,
}) {
  return Stream<T>.multi((controller) {
    StreamSubscription<T>? sub;
    var cancelled = false;
    var retries = 0;
    var hasEmitted = false;

    Future<void> listenNow() async {
      if (cancelled) return;
      await SupabaseConfig.ensureFreshSession();
      if (cancelled) return;

      if (restFallback != null) {
        try {
          final initial = await SupabaseConfig.runWithAuthRetry(restFallback);
          if (!cancelled) {
            hasEmitted = true;
            controller.add(initial);
          }
        } catch (_) {}
      }

      if (cancelled) return;
      sub = createStream().listen(
        (data) async {
          retries = 0;
          if (cancelled) return;
          if (data is List && data.isEmpty && restFallback != null) {
            try {
              final verified =
                  await SupabaseConfig.runWithAuthRetry(restFallback);
              if (!cancelled) {
                hasEmitted = true;
                controller.add(verified);
              }
              return;
            } catch (_) {
              if (hasEmitted) return;
            }
          }
          if (!cancelled) {
            hasEmitted = true;
            controller.add(data);
          }
        },
        onError: (Object error, StackTrace stack) async {
          if (cancelled) return;
          final msg = error.toString().toLowerCase();
          final isTokenOrChannelIssue = msg.contains('expired') ||
              msg.contains('jwt') ||
              msg.contains('42501') ||
              msg.contains('unauthorized') ||
              msg.contains('permission denied') ||
              msg.contains('channelerror') ||
              msg.contains('realtimesubscribeexception');
          if (isTokenOrChannelIssue && retries < 4) {
            retries++;
            await sub?.cancel();
            await SupabaseConfig.ensureFreshSession(force: true);
            await Future<void>.delayed(const Duration(milliseconds: 600));
            if (!cancelled) {
              await listenNow();
            }
            return;
          }
          controller.addError(error, stack);
        },
        onDone: () {
          if (!cancelled) controller.close();
        },
      );
    }

    listenNow();

    controller.onCancel = () async {
      cancelled = true;
      await sub?.cancel();
    };
  });
}
