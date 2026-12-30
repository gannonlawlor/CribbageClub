import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_provider.dart';
import '../services/push_notification_service.dart';
import '../../config/routes.dart';
import '../../features/lobby/state/matchmaking_provider.dart';

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  return PushNotificationService(
    restClient: ref.read(restClientProvider),
    routerGetter: () => ref.read(routerProvider),
    onGameFound: (data) =>
        ref.read(matchmakingProvider.notifier).handleForegroundPush(data),
  );
});

/// Side-effect provider: initializes push on login, tears down on logout.
final pushNotificationSyncProvider = Provider<void>((ref) {
  // Has to happen while the session is still valid. Otherwise the server keeps
  // the token and goes on sending this device the old account's notifications.
  ref.onDispose(
    ref
        .read(authProvider.notifier)
        .addBeforeLogout(
          () => ref.read(pushNotificationServiceProvider).unregisterToken(),
        ),
  );

  ref.listen<AuthState>(authProvider, (previous, next) {
    final wasLoggedIn = previous?.isLoggedIn ?? false;
    final isNowLoggedIn = next.isLoggedIn;

    if (!wasLoggedIn && isNowLoggedIn) {
      ref.read(pushNotificationServiceProvider).initialize();
    }
    if (wasLoggedIn && !isNowLoggedIn) {
      ref.read(pushNotificationServiceProvider).unregisterToken();
    }
  });
});
