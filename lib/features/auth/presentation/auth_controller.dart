import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/models/app_user.dart';
import '../../notifications/data/push_notification_service.dart';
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
      // Sync user language preference & automatically request notification
      // permission + register FCM push token on the device.
      ref.read(localeControllerProvider.notifier).syncFromRemote(user.uid);
      PushNotificationService.instance.requestPermissionAndRegister();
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

/// Selected Vibhag ('A' or 'B') for Main Admin. Co-Admins and Members are
/// automatically scoped to their own assigned Vibhag.
final selectedAdminVibhagProvider = StateProvider<String>((ref) => 'A');

final activeVibhagProvider = Provider<String>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null || user.isMainAdmin) {
    return ref.watch(selectedAdminVibhagProvider);
  }
  return user.vibhag == 'B' ? 'B' : 'A';
});
