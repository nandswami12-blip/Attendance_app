import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/models/app_user.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

class CurrentAppUserNotifier extends Notifier<AsyncValue<AppUser?>> {
  @override
  AsyncValue<AppUser?> build() {
    return const AsyncData(null);
  }

  void setUser(AppUser? user) {
    state = AsyncData(user);
    if (user != null) {
      // Sync user language preference in background without blocking navigation
      ref.read(localeControllerProvider.notifier).syncFromRemote(user.uid);
    }
  }

  void clear() {
    state = const AsyncData(null);
  }
}

final currentAppUserProvider =
    NotifierProvider<CurrentAppUserNotifier, AsyncValue<AppUser?>>(
  CurrentAppUserNotifier.new,
);
