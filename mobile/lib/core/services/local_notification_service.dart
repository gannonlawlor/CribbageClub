import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/routes.dart';

final localNotificationServiceProvider = Provider<LocalNotificationService>((
  ref,
) {
  return LocalNotificationService(routerGetter: () => ref.read(routerProvider));
});

/// Notifications this device posts itself, for news that arrives over the
/// socket while the app isn't in front. The server covers every other
/// backgrounded case with a push.
class LocalNotificationService {
  static const _channel = AndroidNotificationChannel(
    'match_found',
    'Match found',
    description: 'When an opponent is found for your game',
    importance: Importance.high,
  );
  static const _gamePrefix = 'game:';

  /// One id, so a newer match replaces an older notification.
  static const _matchFoundId = 1;

  final GoRouter Function() _routerGetter;
  final _plugin = FlutterLocalNotificationsPlugin();

  LocalNotificationService({required GoRouter Function() routerGetter})
    : _routerGetter = routerGetter;

  Future<void> initialize() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          // Push setup asks for permission; asking here would prompt users who
          // haven't signed in.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) =>
            _openPayload(response.payload),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);

      // A tap that started the app isn't delivered to the callback above.
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _openPayload(launch?.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('[LocalNotifications] Unavailable: $e');
    }
  }

  Future<void> showMatchFound(String gameId, String? opponentName) async {
    try {
      await _plugin.show(
        id: _matchFoundId,
        title: 'Game Found!',
        body: opponentName == null
            ? 'Your match is ready'
            : 'Your match against $opponentName is ready',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: '$_gamePrefix$gameId',
      );
    } catch (e) {
      debugPrint('[LocalNotifications] Failed to show match found: $e');
    }
  }

  void _openPayload(String? payload) {
    if (payload == null || !payload.startsWith(_gamePrefix)) return;
    _routerGetter().go('/game/${payload.substring(_gamePrefix.length)}');
  }
}
