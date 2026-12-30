import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../../config/constants.dart';
import '../auth/auth_service.dart';
import '../models/websocket_messages.dart';

enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  failed,
}

class WebSocketClient {
  final AuthService _authService;
  final String _url;
  StompClient? _stompClient;
  final Map<String, StompUnsubscribe> _subscriptions = {};

  // Reconnection state
  ConnectionStatus _status = ConnectionStatus.disconnected;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;

  /// Bumped on every dial and disconnect, so callbacks from a connection that
  /// has since been replaced or closed are ignored.
  int _generation = 0;
  static const int _maxReconnectAttempts = 10;
  static const Duration _maxBackoff = Duration(seconds: 30);

  // Track subscription details for re-subscribe after reconnect
  final Map<String, _SubscriptionInfo> _pendingSubscriptions = {};

  // Callbacks
  void Function()? _onConnectCallback;
  void Function(StompFrame)? _onErrorCallback;
  final List<void Function(ConnectionStatus)> _statusListeners = [];
  final Set<void Function(Map<String, dynamic>)> _notificationListeners = {};

  WebSocketClient({
    required AuthService authService,
    String url = AppConstants.wsUrl,
  }) : _authService = authService,
       _url = url;

  ConnectionStatus get status => _status;
  bool get isConnected => _stompClient?.connected ?? false;

  /// Calls [listener] on every status change until it is removed, including
  /// across [reset].
  void addStatusListener(void Function(ConnectionStatus) listener) =>
      _statusListeners.add(listener);

  void removeStatusListener(void Function(ConnectionStatus) listener) =>
      _statusListeners.remove(listener);

  void _setStatus(ConnectionStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      for (final listener in [..._statusListeners]) {
        listener(newStatus);
      }
    }
  }

  /// Connects, or takes over the existing connection: [onConnect] runs now if
  /// the socket is already up, and again after every reconnect.
  Future<void> connect({
    required void Function() onConnect,
    required void Function(StompFrame) onError,
  }) async {
    _onConnectCallback = onConnect;
    _onErrorCallback = onError;

    if (isConnected) {
      onConnect();
      return;
    }
    // A dial already in flight picks up the new callbacks.
    if (_status == ConnectionStatus.connecting) return;

    _reconnectTimer?.cancel();
    _reconnectAttempts = 0;
    _setStatus(ConnectionStatus.connecting);
    await _doConnect();
  }

  /// Brings the socket up for callers that only need subscriptions, without
  /// displacing the callbacks of a game that already connected it.
  Future<void> connectIfNeeded() async {
    if (_onConnectCallback == null) {
      await connect(onConnect: () {}, onError: (_) {});
    } else {
      reconnectIfNeeded();
    }
  }

  /// Closes the socket on purpose, without scheduling a reconnect.
  /// Subscriptions are remembered, so [reconnectIfNeeded] restores them.
  void disconnect() {
    _generation++;
    _reconnectTimer?.cancel();
    _setStatus(ConnectionStatus.disconnected);
    _closeClient();
  }

  /// Disconnects and forgets every subscription, for when the signed-in user
  /// changes: the socket is authenticated as whoever opened it.
  void reset() {
    disconnect();
    _pendingSubscriptions.clear();
    _notificationListeners.clear();
    _onConnectCallback = null;
    _onErrorCallback = null;
  }

  void _closeClient() {
    _subscriptions.clear();
    final client = _stompClient;
    _stompClient = null;
    try {
      client?.deactivate();
    } catch (e) {
      debugPrint('[WebSocket] Error closing connection: $e');
    }
  }

  Future<void> _doConnect() async {
    final generation = ++_generation;
    // The STOMP library retries by itself, so an abandoned client would come
    // back as a second live connection.
    _closeClient();

    final token = await _authService.getToken();
    if (generation != _generation) return;

    _stompClient = StompClient(
      config: StompConfig.sockJS(
        url: _url,
        stompConnectHeaders: {
          if (token != null) 'Authorization': 'Bearer $token',
        },
        onConnect: (frame) {
          if (generation != _generation) return;
          _reconnectAttempts = 0;
          // Subscribe before announcing the connection, so a listener that
          // catches up over REST can't miss what happens in between.
          _resubscribeAll();
          _setStatus(ConnectionStatus.connected);
          _onConnectCallback?.call();
        },
        onStompError: (frame) {
          debugPrint('[WebSocket] STOMP error: ${frame.body}');
          if (generation != _generation) return;
          _onErrorCallback?.call(frame);
        },
        onWebSocketError: (error) {
          debugPrint('[WebSocket] WebSocket error: $error');
          if (generation != _generation) return;
          _handleDisconnect();
        },
        onDisconnect: (frame) {
          debugPrint('[WebSocket] Disconnected');
          if (generation != _generation) return;
          _handleDisconnect();
        },
      ),
    );

    _stompClient!.activate();
  }

  void _handleDisconnect() {
    // Clear active subscriptions (connection is gone)
    _subscriptions.clear();

    if (_status == ConnectionStatus.disconnected ||
        _status == ConnectionStatus.failed) {
      return; // Intentional disconnect or already gave up
    }

    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      debugPrint('[WebSocket] Max reconnect attempts reached, giving up');
      _setStatus(ConnectionStatus.failed);
      return;
    }

    _setStatus(ConnectionStatus.reconnecting);
    _reconnectAttempts++;
    debugPrint(
      '[WebSocket] Reconnect attempt $_reconnectAttempts/$_maxReconnectAttempts',
    );

    // Exponential backoff: 1s, 2s, 4s, 8s, 16s, 30s, 30s...
    final delaySeconds = (1 << (_reconnectAttempts - 1)).clamp(
      1,
      _maxBackoff.inSeconds,
    );
    final delay = Duration(seconds: delaySeconds);

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_status == ConnectionStatus.reconnecting) {
        _doConnect();
      }
    });
  }

  void _resubscribeAll() {
    for (final entry in _pendingSubscriptions.entries) {
      final info = entry.value;
      _subscriptions[entry.key] = _stompClient!.subscribe(
        destination: info.destination,
        callback: info.callback,
      );
    }
  }

  void subscribeToGame(
    String gameId, {
    required void Function(GameStateUpdateMessage) onStateUpdate,
  }) {
    final key = 'game-$gameId';
    _subscriptions[key]?.call(unsubscribeHeaders: {});

    void callback(StompFrame frame) {
      if (frame.body == null) return;
      final json = jsonDecode(frame.body!) as Map<String, dynamic>;
      final message = GameStateUpdateMessage.fromJson(json);
      onStateUpdate(message);
    }

    _pendingSubscriptions[key] = _SubscriptionInfo(
      '/topic/game/$gameId',
      callback,
    );

    if (isConnected) {
      _subscriptions[key] = _stompClient!.subscribe(
        destination: '/topic/game/$gameId',
        callback: callback,
      );
    }
  }

  void subscribeToUserState({
    required void Function(GameStateUpdateMessage) onStateUpdate,
  }) {
    _subscriptions['user-state']?.call(unsubscribeHeaders: {});

    void callback(StompFrame frame) {
      if (frame.body == null) return;
      final json = jsonDecode(frame.body!) as Map<String, dynamic>;
      final message = GameStateUpdateMessage.fromJson(json);
      onStateUpdate(message);
    }

    _pendingSubscriptions['user-state'] = _SubscriptionInfo(
      '/user/queue/game-state',
      callback,
    );

    if (isConnected) {
      _subscriptions['user-state'] = _stompClient!.subscribe(
        destination: '/user/queue/game-state',
        callback: callback,
      );
    }
  }

  void subscribeToErrors({required void Function(GameErrorMessage) onError}) {
    _subscriptions['user-errors']?.call(unsubscribeHeaders: {});

    void callback(StompFrame frame) {
      if (frame.body == null) return;
      final json = jsonDecode(frame.body!) as Map<String, dynamic>;
      onError(GameErrorMessage.fromJson(json));
    }

    _pendingSubscriptions['user-errors'] = _SubscriptionInfo(
      '/user/queue/errors',
      callback,
    );

    if (isConnected) {
      _subscriptions['user-errors'] = _stompClient!.subscribe(
        destination: '/user/queue/errors',
        callback: callback,
      );
    }
  }

  /// Everything the server sends this user outside a game, as raw JSON. The
  /// queue is shared by several features, told apart by the `type` field, so
  /// every caller's [onNotification] gets every message, until [reset].
  void subscribeToNotifications({
    required void Function(Map<String, dynamic>) onNotification,
  }) {
    _notificationListeners.add(onNotification);
    if (_pendingSubscriptions.containsKey('user-notifications')) return;

    void callback(StompFrame frame) {
      if (frame.body == null) return;
      final json = jsonDecode(frame.body!) as Map<String, dynamic>;
      for (final listener in [..._notificationListeners]) {
        listener(json);
      }
    }

    _pendingSubscriptions['user-notifications'] = _SubscriptionInfo(
      '/user/queue/notifications',
      callback,
    );

    if (isConnected) {
      _subscriptions['user-notifications'] = _stompClient!.subscribe(
        destination: '/user/queue/notifications',
        callback: callback,
      );
    }
  }

  void joinGame(String gameId) {
    if (!isConnected) return;
    _stompClient?.send(
      destination: '/app/game/join',
      body: jsonEncode({'gameId': gameId}),
    );
  }

  void leaveGame(String gameId) {
    if (!isConnected) return;
    _stompClient?.send(
      destination: '/app/game/leave',
      body: jsonEncode({'gameId': gameId}),
    );
  }

  void unsubscribeFromGame(String gameId) {
    final key = 'game-$gameId';
    _subscriptions[key]?.call(unsubscribeHeaders: {});
    _subscriptions.remove(key);
    _pendingSubscriptions.remove(key);
  }

  /// Re-initiate connection if disconnected or failed (e.g. after app resume).
  /// No-ops if already connected or reconnecting.
  void reconnectIfNeeded() {
    if (isConnected ||
        _status == ConnectionStatus.connecting ||
        _status == ConnectionStatus.reconnecting) {
      return;
    }
    if (_onConnectCallback == null || _onErrorCallback == null) return;
    _reconnectAttempts = 0;
    _setStatus(ConnectionStatus.connecting);
    _doConnect();
  }
}

class _SubscriptionInfo {
  final String destination;
  final void Function(StompFrame) callback;

  _SubscriptionInfo(this.destination, this.callback);
}
