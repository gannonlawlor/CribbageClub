import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import '../api/rest_client.dart';
import 'firebase_availability.dart';

class PushNotificationService {
  final RestClient _restClient;
  final GoRouter Function() _routerGetter;
  final void Function(Map<String, dynamic> data)? _onGameFound;
  String? _currentToken;
  bool _listening = false;

  PushNotificationService({
    required RestClient restClient,
    required GoRouter Function() routerGetter,
    void Function(Map<String, dynamic> data)? onGameFound,
  }) : _restClient = restClient,
       _routerGetter = routerGetter,
       _onGameFound = onGameFound;

  Future<void> initialize() async {
    // No Firebase config in this build — every call below would throw.
    if (!isFirebaseAvailable) {
      debugPrint('[Push] Firebase unavailable; skipping push setup');
      return;
    }

    final messaging = FirebaseMessaging.instance;

    // Request permission (shows dialog on iOS)
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      debugPrint('[Push] Permission denied');
      return;
    }

    // Listeners go first, and only once per run: this is called again on every
    // sign-in, and getToken below can throw.
    if (!_listening) {
      _listening = true;

      messaging.onTokenRefresh.listen(_registerToken);

      // The system shows nothing for a push that arrives in the foreground.
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // Handle notification taps when app is in background
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      // Handle notification that launched the app from terminated state
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleNotificationTap(initialMessage);
      }
    }

    // Get FCM token and register with backend
    try {
      final token = await messaging.getToken();
      if (token != null) {
        await _registerToken(token);
      }
    } catch (e) {
      // On iOS this throws until APNs has issued a device token, which on a
      // first launch is usually still pending. onTokenRefresh delivers it.
      debugPrint('[Push] No token yet: $e');
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    if (message.data['type'] == 'GAME_FOUND') {
      _onGameFound?.call(message.data);
    }
  }

  Future<void> _registerToken(String token) async {
    _currentToken = token;
    final platform = Platform.isIOS ? 'IOS' : 'ANDROID';
    try {
      await _restClient.registerDeviceToken(token, platform);
      debugPrint('[Push] Device token registered');
    } catch (e) {
      debugPrint('[Push] Failed to register device token: $e');
    }
  }

  /// Re-registers the current FCM token with the backend if one exists.
  /// Handles the case where initial registration failed due to no connectivity.
  Future<void> reRegisterTokenIfNeeded() async {
    if (_currentToken != null) {
      await _registerToken(_currentToken!);
    }
  }

  Future<void> unregisterToken() async {
    if (_currentToken != null) {
      try {
        await _restClient.unregisterDeviceToken(_currentToken!);
        debugPrint('[Push] Device token unregistered');
      } catch (e) {
        debugPrint('[Push] Failed to unregister device token: $e');
      }
      _currentToken = null;
    }
  }

  /// Stops this device receiving pushes for a deleted account. The server has
  /// already dropped the token, so there is nothing to unregister there.
  Future<void> forgetDevice() async {
    _currentToken = null;
    if (!isFirebaseAvailable) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('[Push] Failed to delete device token: $e');
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    final data = message.data;
    final type = data['type'];
    final router = _routerGetter();

    switch (type) {
      case 'FRIEND_REQUEST':
      case 'CHALLENGE_RECEIVED':
        router.go('/friends');
      case 'GAME_FOUND':
        final gameId = data['gameId'];
        if (gameId != null) {
          router.go('/game/$gameId');
        }
      case 'ACHIEVEMENT_UNLOCKED':
        router.go('/me');
    }
  }
}
