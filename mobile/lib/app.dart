import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/routes.dart';
import 'config/theme/theme_provider.dart';
import 'core/providers/app_lifecycle_provider.dart';
import 'core/providers/notifications_provider.dart';
import 'core/providers/push_notification_provider.dart';
import 'core/services/auth_game_sync_provider.dart';
import 'core/services/connectivity_sync_provider.dart';
import 'core/services/local_notification_service.dart';
import 'features/game/state/game_providers.dart';
import 'features/lobby/state/matchmaking_provider.dart';
import 'features/lobby/widgets/matchmaking_overlay.dart';
import 'shared/utils/responsive.dart';
import 'shared/widgets/notification_banner.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(localNotificationServiceProvider).initialize();
      ref.read(matchmakingProvider.notifier).restore();
      ref.read(notificationsProvider.notifier).start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _enforceOrientationPolicy(BuildContext context) {
    if (Responsive.isTabletDevice(context)) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(appLifecycleProvider.notifier).state = state;
    if (state == AppLifecycleState.paused) {
      ref.read(matchmakingProvider.notifier).pause();
      // Close the socket rather than let the OS suspend it: the server only
      // pushes to users it believes are offline, and a suspended socket can
      // look alive for minutes.
      ref.read(webSocketClientProvider).disconnect();
    }
    if (state == AppLifecycleState.resumed) {
      ref.read(webSocketClientProvider).reconnectIfNeeded();
      ref.read(matchmakingProvider.notifier).restore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeProvider);
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final resolvedMode = resolveThemeMode(themeMode, platformBrightness);
    ref.watch(authGameSyncProvider);
    ref.watch(connectivitySyncProvider);
    ref.watch(pushNotificationSyncProvider);

    return MaterialApp.router(
      title: 'Cribbage Club',
      theme: buildThemeData(resolvedMode),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        _enforceOrientationPolicy(context);
        // Matchmaking and notification banners overlay the whole app, above
        // navigation.
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            const MatchmakingOverlayHost(),
            const NotificationBannerHost(),
          ],
        );
      },
    );
  }
}
