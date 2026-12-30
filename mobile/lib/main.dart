import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'app.dart';
import 'config/theme/theme_provider.dart';
import 'core/auth/auth_provider.dart';
import 'core/auth/auth_service.dart';
import 'core/providers/push_notification_provider.dart';
import 'core/services/firebase_availability.dart';
import 'core/services/local_game_history_provider.dart';
import 'core/services/settings_provider.dart';
import 'core/services/settings_service.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // Hold the native launch splash through async startup (Firebase, the Rust
  // engine, saved auth and settings) so there's no blank frame before the
  // first screen is ready.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  await initializeFirebase();
  await RustLib.init(
    externalLibrary: Platform.isIOS
        ? ExternalLibrary.process(iKnowHowToUseIt: true)
        : null,
  );
  // Allow all orientations at startup; runtime policy applied per-device in App.builder
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  final authService = AuthService();
  final savedAuth = await authService.loadSavedAuth();
  setInitialAuthData(savedAuth);

  // Load persisted settings before runApp to prevent flash of wrong theme
  final settingsService = SettingsService();
  final saved = await settingsService.loadAll();
  final initialTheme = switch (saved.themeMode) {
    'dark' => AppThemeMode.classicDark,
    'system' => AppThemeMode.system,
    _ => AppThemeMode.classicLight,
  };
  setInitialSettings(
    SettingsState(
      soundEnabled: saved.soundEnabled,
      hapticsEnabled: saved.hapticsEnabled,
      themeMode: initialTheme,
      autoDeal: saved.autoDeal,
      autoCut: saved.autoCut,
      autoGo: saved.autoGo,
      autoPlayAll: saved.autoPlayAll,
      autoPlayPegging: saved.autoPlayPegging,
      animationSpeed: saved.animationSpeed,
      puzzlePickDiscards: saved.puzzlePickDiscards,
      opponentHandDisplay: OpponentHandDisplay.fromStorage(
        saved.opponentHandDisplay,
      ),
      showLearnTile: saved.showLearnTile,
    ),
  );

  final container = ProviderContainer(
    overrides: [themeProvider.overrideWith((_) => initialTheme)],
  );

  // If already logged in from a previous session, upload any remaining local games
  // and initialize push notifications
  if (savedAuth != null) {
    container.read(gameUploadServiceProvider).uploadAllLocalGames();
    container.read(pushNotificationServiceProvider).initialize();
  }

  runApp(UncontrolledProviderScope(container: container, child: const App()));
  // First frame is up — let the splash go.
  FlutterNativeSplash.remove();
}
