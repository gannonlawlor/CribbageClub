import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/rest_client.dart';
import '../../../core/api/websocket_client.dart';
import '../../../core/auth/auth_provider.dart';
import '../../../core/models/lobby.dart';
import '../../../core/models/websocket_messages.dart';
import '../../../core/providers/app_lifecycle_provider.dart';
import '../../../core/services/local_notification_service.dart';
import '../../game/state/game_providers.dart';

enum MatchmakingStatus { idle, searching, found, expired }

class MatchmakingState {
  final MatchmakingStatus status;
  final String? lobbyId;

  /// Set when [status] is found.
  final String? gameId;
  final String? opponentName;

  /// When the search began, for the elapsed timer.
  final DateTime? startedAt;

  const MatchmakingState({
    this.status = MatchmakingStatus.idle,
    this.lobbyId,
    this.gameId,
    this.opponentName,
    this.startedAt,
  });
}

/// The quick-match search. It belongs to the app rather than a screen, so it
/// carries on while the player does something else.
///
/// A match is announced over the socket, by push, and by polling the lobby.
/// They overlap on purpose, since the socket doesn't replay what it missed, and
/// all end in [_onGameFound], which is idempotent. Nothing here navigates.
class MatchmakingNotifier extends StateNotifier<MatchmakingState> {
  static const _pollInterval = Duration(seconds: 3);
  static const _handledKey = 'matchmaking_handled_games';
  static const _maxHandled = 20;

  final RestClient _restClient;
  final WebSocketClient _wsClient;
  final AuthState Function() _auth;
  final AppLifecycleState Function() _lifecycle;
  final void Function(String gameId, String? opponentName) _notifyMatchFound;

  Timer? _pollTimer;
  Future<MatchmakingState>? _starting;
  Future<void>? _restoring;

  /// Games already opened or dismissed. The server goes on reporting a started
  /// quick-match for a while, and it shouldn't be announced twice.
  List<String>? _handledGames;

  MatchmakingNotifier({
    required RestClient restClient,
    required WebSocketClient wsClient,
    required AuthState Function() auth,
    required AppLifecycleState Function() lifecycle,
    required void Function(String gameId, String? opponentName)
    notifyMatchFound,
  }) : _restClient = restClient,
       _wsClient = wsClient,
       _auth = auth,
       _lifecycle = lifecycle,
       _notifyMatchFound = notifyMatchFound,
       super(const MatchmakingState());

  bool get _isPaused => _lifecycle() == AppLifecycleState.paused;

  bool _isSearching(String lobbyId) =>
      mounted &&
      state.status == MatchmakingStatus.searching &&
      state.lobbyId == lobbyId;

  /// Joins the queue and returns the resulting state: searching, or found when
  /// an opponent was already waiting. Returns the current search or unopened
  /// game if there is one, since queueing again would start a second game.
  Future<MatchmakingState> start() =>
      _starting ??= _start().whenComplete(() => _starting = null);

  Future<MatchmakingState> _start() async {
    await _restoring;
    if (state.status == MatchmakingStatus.searching ||
        state.status == MatchmakingStatus.found) {
      return state;
    }

    final userId = _auth().userId;
    final result = await _restClient.quickMatch();
    if (!mounted || _auth().userId != userId) return state;

    final game = result.gameState;
    if (game != null) {
      _onGameFound(
        game.gameId,
        lobbyId: result.lobby.id,
        opponentName: _opponentIn(result.lobby),
      );
    } else {
      _search(result.lobby.id, DateTime.now());
    }
    return state;
  }

  void _search(String lobbyId, DateTime startedAt) {
    state = MatchmakingState(
      status: MatchmakingStatus.searching,
      lobbyId: lobbyId,
      startedAt: startedAt,
    );
    _resumeSearch();
  }

  /// Polls and listens for the match, unless the app is in the background,
  /// where the socket has to stay down for the server to send a push.
  void _resumeSearch() {
    if (_isPaused) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _poll());
    _wsClient.subscribeToNotifications(onNotification: handleNotification);
    _wsClient.connectIfNeeded();
  }

  Future<void> _poll() async {
    final lobbyId = state.lobbyId;
    if (lobbyId == null || !_isSearching(lobbyId)) return;
    try {
      final lobby = await _restClient.getLobby(lobbyId);
      // In the background, telling the player is left to the push.
      if (!_isSearching(lobbyId) || _isPaused) return;
      _applyStartedLobby(lobby);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404 && _isSearching(lobbyId)) _expire();
    } catch (e) {
      debugPrint('[Matchmaking] Poll failed for $lobbyId: $e');
    }
  }

  void _applyStartedLobby(Lobby lobby) {
    final gameId = lobby.gameId;
    if (lobby.status != LobbyStatus.inGame || gameId == null) return;
    _onGameFound(gameId, lobbyId: lobby.id, opponentName: _opponentIn(lobby));
  }

  String? _opponentIn(Lobby lobby) {
    final me = _auth().userId;
    for (final player in lobby.players) {
      if (player.id != me) return player.name;
    }
    return null;
  }

  /// Handles a message from the user notification queue, ignoring any that
  /// aren't about a found game.
  void handleNotification(Map<String, dynamic> json) {
    if (json['type'] != 'GAME_FOUND') return;
    final message = GameFoundMessage.fromJson(json);
    final isNew = _onGameFound(
      message.gameId,
      lobbyId: message.lobbyId,
      opponentName: message.opponentName,
    );
    // The socket outlived the app leaving the screen, so the server took the
    // player for online and sent no push.
    if (isNew && _lifecycle() != AppLifecycleState.resumed) {
      _notifyMatchFound(message.gameId, message.opponentName);
    }
  }

  /// Handles a GAME_FOUND push that arrived with the app open, which the
  /// server sends when the socket has dropped.
  void handleForegroundPush(Map<String, dynamic> data) {
    final gameId = data['gameId'];
    if (gameId is! String) return;
    _onGameFound(
      gameId,
      lobbyId: data['lobbyId'] as String?,
      opponentName: data['opponentName'] as String?,
    );
  }

  /// Returns whether this was news.
  bool _onGameFound(String gameId, {String? lobbyId, String? opponentName}) {
    if (!mounted || (_handledGames?.contains(gameId) ?? false)) return false;
    if (state.status == MatchmakingStatus.found && state.gameId == gameId) {
      return false;
    }
    // Another lobby of theirs started, such as a private game. That screen
    // opens it, and this search is still queued.
    if (state.status == MatchmakingStatus.searching &&
        lobbyId != null &&
        lobbyId != state.lobbyId) {
      return false;
    }
    _pollTimer?.cancel();
    state = MatchmakingState(
      status: MatchmakingStatus.found,
      lobbyId: lobbyId ?? state.lobbyId,
      gameId: gameId,
      opponentName: opponentName,
    );
    return true;
  }

  void _expire() {
    _pollTimer?.cancel();
    state = MatchmakingState(
      status: MatchmakingStatus.expired,
      lobbyId: state.lobbyId,
    );
  }

  /// Leaves the queue.
  Future<void> cancel() async {
    final lobbyId = state.lobbyId;
    if (state.status != MatchmakingStatus.searching || lobbyId == null) return;
    _toIdle();
    try {
      await _restClient.leaveLobby(lobbyId);
    } catch (e) {
      debugPrint('[Matchmaking] Failed to leave $lobbyId: $e');
      await _recoverFailedCancel(lobbyId);
    }
  }

  /// The server refuses to leave a lobby whose game just started. That game is
  /// real and its clock may be running, so say so rather than drop it.
  Future<void> _recoverFailedCancel(String lobbyId) async {
    try {
      final lobby = await _restClient.getLobby(lobbyId);
      if (!mounted ||
          !_auth().isLoggedIn ||
          state.status != MatchmakingStatus.idle) {
        return;
      }
      if (lobby.status == LobbyStatus.waiting) {
        _search(lobbyId, _createdAt(lobby));
      } else {
        _applyStartedLobby(lobby);
      }
    } catch (e) {
      debugPrint('[Matchmaking] Could not check $lobbyId after cancel: $e');
    }
  }

  /// Dismisses a found or expired banner.
  void clear() {
    final gameId = state.gameId;
    if (gameId != null) _markHandled(gameId);
    _toIdle();
  }

  /// Records that the player is in [gameId], however they got there, so it is
  /// no longer announced.
  void gameOpened(String gameId) {
    _markHandled(gameId);
    if (state.gameId == gameId) _toIdle();
  }

  /// Forgets everything without telling the server, for when the signed-in
  /// user changes.
  void reset() => _toIdle();

  void _toIdle() {
    _pollTimer?.cancel();
    if (mounted) state = const MatchmakingState();
  }

  /// Stops polling while the app is in the background.
  void pause() => _pollTimer?.cancel();

  /// Catches up after the app was closed or in the background: carries on a
  /// search that is still queued, or announces the game it became.
  Future<void> restore() =>
      _restoring ??= _restore().whenComplete(() => _restoring = null);

  Future<void> _restore() async {
    final auth = _auth();
    if (!auth.isLoggedIn || auth.isGuest || _isPaused) return;

    if (state.status == MatchmakingStatus.searching) {
      final lobbyId = state.lobbyId!;
      await _poll();
      if (_isSearching(lobbyId)) _resumeSearch();
      return;
    }
    if (state.status != MatchmakingStatus.idle) return;

    try {
      await _loadHandled();
      final lobby = await _restClient.getMyQuickMatch();
      if (lobby == null ||
          !mounted ||
          state.status != MatchmakingStatus.idle ||
          _auth().userId != auth.userId) {
        return;
      }
      if (lobby.status == LobbyStatus.waiting) {
        _search(lobby.id, _createdAt(lobby));
      } else {
        _applyStartedLobby(lobby);
      }
    } catch (e) {
      debugPrint('[Matchmaking] Restore failed: $e');
    }
  }

  DateTime _createdAt(Lobby lobby) =>
      DateTime.tryParse(lobby.createdAt) ?? DateTime.now();

  Future<List<String>> _loadHandled() async {
    if (_handledGames == null) {
      final prefs = await SharedPreferences.getInstance();
      _handledGames ??= [...?prefs.getStringList(_handledKey)];
    }
    return _handledGames!;
  }

  Future<void> _markHandled(String gameId) async {
    // Synchronously when already loaded, so a duplicate message arriving right
    // behind this can't slip through.
    final handled = _handledGames ?? await _loadHandled();
    if (handled.contains(gameId)) return;
    handled.add(gameId);
    if (handled.length > _maxHandled) {
      handled.removeRange(0, handled.length - _maxHandled);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_handledKey, handled);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}

final matchmakingProvider =
    StateNotifierProvider<MatchmakingNotifier, MatchmakingState>((ref) {
      final wsClient = ref.read(webSocketClientProvider);
      final notifier = MatchmakingNotifier(
        restClient: ref.read(restClientProvider),
        wsClient: wsClient,
        auth: () => ref.read(authProvider),
        lifecycle: () => ref.read(appLifecycleProvider),
        notifyMatchFound: (gameId, opponentName) => ref
            .read(localNotificationServiceProvider)
            .showMatchFound(gameId, opponentName),
      );

      ref.onDispose(
        ref.read(authProvider.notifier).addBeforeLogout(notifier.cancel),
      );
      ref.listen<AuthState>(authProvider, (previous, next) {
        if (previous?.userId == next.userId) return;
        if (previous?.userId != null) {
          notifier.reset();
          wsClient.reset();
        }
        if (next.isLoggedIn) notifier.restore();
      });
      return notifier;
    });
