import 'package:cribbage_club/config/routes.dart';
import 'package:cribbage_club/config/theme/theme_provider.dart';
import 'package:cribbage_club/core/api/rest_client.dart';
import 'package:cribbage_club/core/api/websocket_client.dart';
import 'package:cribbage_club/core/auth/auth_provider.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/core/models/join_by_code_result.dart';
import 'package:cribbage_club/core/models/lobby.dart';
import 'package:cribbage_club/core/providers/app_lifecycle_provider.dart';
import 'package:cribbage_club/core/services/local_notification_service.dart';
import 'package:cribbage_club/features/game/state/game_providers.dart';
import 'package:cribbage_club/features/lobby/screens/lobby_waiting_screen.dart';
import 'package:cribbage_club/features/lobby/state/matchmaking_provider.dart';
import 'package:cribbage_club/features/lobby/widgets/matchmaking_overlay.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

DioException _httpError(int status) {
  final options = RequestOptions(path: '/');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status),
  );
}

const _me = LobbyPlayer(id: 'me', name: 'Me', joinedAt: '');
const _molly = LobbyPlayer(id: 'molly', name: 'Molly', joinedAt: '');

Lobby _waiting([String id = 'l1']) => Lobby(
  id: id,
  name: 'Quick Game',
  createdAt: DateTime.now()
      .subtract(const Duration(seconds: 42))
      .toIso8601String(),
  players: const [_me],
);

Lobby _started({String id = 'l1', String gameId = 'g1'}) => Lobby(
  id: id,
  name: 'Quick Game',
  createdAt: '2026-01-01T00:00:00Z',
  status: LobbyStatus.inGame,
  gameId: gameId,
  players: const [_me, _molly],
);

class _FakeRest extends RestClient {
  _FakeRest() : super(authService: AuthService());

  JoinByCodeResult quickMatchResult = JoinByCodeResult(lobby: _waiting());
  int quickMatchCalls = 0;

  /// What the server says about any lobby; null is a 404.
  Lobby? lobby = _waiting();
  int lobbyCalls = 0;
  Lobby? mine;
  final left = <String>[];
  bool refuseLeave = false;

  @override
  Future<JoinByCodeResult> quickMatch() async {
    quickMatchCalls++;
    return quickMatchResult;
  }

  @override
  Future<Lobby> getLobby(String lobbyId) async {
    lobbyCalls++;
    return lobby ?? (throw _httpError(404));
  }

  @override
  Future<Lobby?> getMyQuickMatch() async => mine;

  @override
  Future<void> leaveLobby(String lobbyId) async {
    if (refuseLeave) throw _httpError(400);
    left.add(lobbyId);
  }
}

class _FakeSocket extends WebSocketClient {
  _FakeSocket() : super(authService: AuthService());

  void Function(Map<String, dynamic>)? push;
  int connects = 0;
  int resets = 0;

  @override
  Future<void> connectIfNeeded() async => connects++;

  @override
  void subscribeToNotifications({
    required void Function(Map<String, dynamic>) onNotification,
  }) => push = onNotification;

  @override
  void reset() => resets++;
}

class _FakeNotifications extends LocalNotificationService {
  _FakeNotifications() : super(routerGetter: () => throw UnimplementedError());

  final shown = <String>[];

  @override
  Future<void> showMatchFound(String gameId, String? opponentName) async =>
      shown.add(gameId);
}

Map<String, dynamic> _gameFound({
  String gameId = 'g1',
  String? lobbyId = 'l1',
}) => {
  'type': 'GAME_FOUND',
  'gameId': gameId,
  'opponentName': 'Molly',
  'lobbyId': lobbyId,
  'timestamp': 1,
};

class _Harness {
  final rest = _FakeRest();
  final socket = _FakeSocket();
  final notifications = _FakeNotifications();
  late final GoRouter router;
  late final ProviderContainer container;

  _Harness({bool isGuest = false}) {
    router = GoRouter(
      routes: [
        for (final path in ['/', '/daily-puzzle'])
          GoRoute(path: path, builder: (_, _) => Text('screen $path')),
        GoRoute(
          path: '/game/:id',
          builder: (_, state) => Text('game ${state.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/lobby/:id',
          builder: (_, state) =>
              LobbyWaitingScreen(lobbyId: state.pathParameters['id']!),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        restClientProvider.overrideWithValue(rest),
        webSocketClientProvider.overrideWithValue(socket),
        localNotificationServiceProvider.overrideWithValue(notifications),
        routerProvider.overrideWithValue(router),
        authProvider.overrideWith(
          (ref) => AuthNotifier(
            AuthService(),
            rest,
            initialAuth: AuthData(
              token: 't',
              userId: 'me',
              username: 'Me',
              isGuest: isGuest,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
  }

  MatchmakingNotifier get notifier =>
      container.read(matchmakingProvider.notifier);
  MatchmakingState get state => container.read(matchmakingProvider);

  void setLifecycle(AppLifecycleState value) =>
      container.read(appLifecycleProvider.notifier).state = value;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: buildThemeData(AppThemeMode.classicDark),
          routerConfig: router,
          builder: (_, child) =>
              Stack(children: [child!, const MatchmakingOverlayHost()]),
        ),
      ),
    );
    await tester.pump();
  }
}

/// Lets a route change and its microtasks settle. pumpAndSettle would never
/// return while the search spinner is animating.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('MatchmakingNotifier', () {
    test('start searches and brings the socket up', () async {
      final h = _Harness();
      final result = await h.notifier.start();

      expect(result.status, MatchmakingStatus.searching);
      expect(h.state.lobbyId, 'l1');
      expect(h.socket.connects, 1);
      expect(h.socket.push, isNotNull);
    });

    test('start does not queue twice', () async {
      final h = _Harness();
      await Future.wait([h.notifier.start(), h.notifier.start()]);
      await h.notifier.start();

      expect(h.rest.quickMatchCalls, 1);
    });

    test('an opponent already waiting is found immediately', () async {
      final h = _Harness();
      h.rest.quickMatchResult = JoinByCodeResult(
        lobby: _started(),
        gameState: const GameState(gameId: 'g1', players: []),
      );
      final result = await h.notifier.start();

      expect(result.status, MatchmakingStatus.found);
      expect(result.gameId, 'g1');
      expect(result.opponentName, 'Molly');
    });

    testWidgets('polling finds the game', (tester) async {
      final h = _Harness();
      await h.notifier.start();
      await tester.pump(const Duration(seconds: 3));
      expect(h.state.status, MatchmakingStatus.searching);

      h.rest.lobby = _started();
      await tester.pump(const Duration(seconds: 3));
      expect(h.state.status, MatchmakingStatus.found);
      expect(h.state.opponentName, 'Molly');

      final calls = h.rest.lobbyCalls;
      await tester.pump(const Duration(seconds: 9));
      expect(h.rest.lobbyCalls, calls, reason: 'polling stops once found');
    });

    testWidgets('polling a deleted lobby expires the search', (tester) async {
      final h = _Harness();
      await h.notifier.start();
      h.rest.lobby = null;
      await tester.pump(const Duration(seconds: 3));

      expect(h.state.status, MatchmakingStatus.expired);
    });

    test('the socket finds the game once, without a notification', () async {
      final h = _Harness();
      await h.notifier.start();
      var changes = 0;
      h.container.listen(matchmakingProvider, (_, _) => changes++);
      h.socket.push!(_gameFound());
      h.socket.push!(_gameFound());

      expect(h.state.status, MatchmakingStatus.found);
      expect(changes, 1);
      expect(h.notifications.shown, isEmpty);
    });

    test('ignores other notifications and other lobbies', () async {
      final h = _Harness();
      await h.notifier.start();
      h.socket.push!({'type': 'FRIEND_REQUEST', 'friendshipId': 'f'});
      h.socket.push!(_gameFound(gameId: 'private', lobbyId: 'l2'));

      expect(h.state.status, MatchmakingStatus.searching);
    });

    test('a push received in the foreground finds the game', () async {
      final h = _Harness();
      await h.notifier.start();
      h.notifier.handleForegroundPush({'type': 'GAME_FOUND', 'gameId': 'g1'});

      expect(h.state.status, MatchmakingStatus.found);
    });

    test('posts one notification if the socket outlives the app', () async {
      final h = _Harness();
      await h.notifier.start();
      h.setLifecycle(AppLifecycleState.paused);
      h.notifier.pause();
      h.socket.push!(_gameFound());
      h.socket.push!(_gameFound());

      expect(h.notifications.shown, ['g1']);
    });

    testWidgets('does not poll in the background', (tester) async {
      final h = _Harness();
      await h.notifier.start();
      h.setLifecycle(AppLifecycleState.paused);
      h.notifier.pause();
      await tester.pump(const Duration(seconds: 9));

      expect(h.rest.lobbyCalls, 0);
    });

    test('cancel leaves the lobby', () async {
      final h = _Harness();
      await h.notifier.start();
      await h.notifier.cancel();

      expect(h.rest.left, ['l1']);
      expect(h.state.status, MatchmakingStatus.idle);
    });

    test('cancelling just too late surfaces the game', () async {
      final h = _Harness();
      await h.notifier.start();
      h.rest
        ..refuseLeave = true
        ..lobby = _started();
      await h.notifier.cancel();

      expect(h.state.status, MatchmakingStatus.found);
      expect(h.state.gameId, 'g1');
    });

    test('signing out leaves the queue and drops the socket', () async {
      final h = _Harness();
      await h.notifier.start();
      await h.container.read(authProvider.notifier).logout();

      expect(h.rest.left, ['l1']);
      expect(h.state.status, MatchmakingStatus.idle);
      expect(h.socket.resets, 1);
    });
  });

  group('restore', () {
    test('picks up a search that is still queued', () async {
      final h = _Harness();
      h.rest.mine = _waiting();
      await h.notifier.restore();

      expect(h.state.status, MatchmakingStatus.searching);
      expect(
        DateTime.now().difference(h.state.startedAt!).inSeconds,
        greaterThanOrEqualTo(42),
      );
      expect(h.socket.connects, 1);
    });

    test('announces a game that started while away', () async {
      final h = _Harness();
      h.rest.mine = _started();
      await h.notifier.restore();

      expect(h.state.status, MatchmakingStatus.found);
      expect(h.state.opponentName, 'Molly');
    });

    test('does not announce a game already opened, even next launch', () async {
      final first = _Harness();
      first.rest.mine = _started();
      await first.notifier.restore();
      first.notifier.gameOpened('g1');
      await first.notifier.restore();
      expect(first.state.status, MatchmakingStatus.idle);
      await pumpEventQueue();

      final relaunched = _Harness();
      relaunched.rest.mine = _started();
      await relaunched.notifier.restore();
      expect(relaunched.state.status, MatchmakingStatus.idle);
    });

    test('stays idle with nothing outstanding', () async {
      final h = _Harness();
      await h.notifier.restore();

      expect(h.state.status, MatchmakingStatus.idle);
    });

    test('expires a search the server no longer has', () async {
      final h = _Harness();
      await h.notifier.start();
      h.rest.lobby = null;
      await h.notifier.restore();

      expect(h.state.status, MatchmakingStatus.expired);
    });

    testWidgets('resumes polling after the background', (tester) async {
      final h = _Harness();
      await h.notifier.start();
      h.setLifecycle(AppLifecycleState.paused);
      h.notifier.pause();
      h.setLifecycle(AppLifecycleState.resumed);
      await h.notifier.restore();
      h.rest.lobby = _started();
      await tester.pump(const Duration(seconds: 3));

      expect(h.state.status, MatchmakingStatus.found);
    });

    test('skips guests, who cannot quick-match', () async {
      final h = _Harness(isGuest: true);
      h.rest.mine = _waiting();
      await h.notifier.restore();

      expect(h.state.status, MatchmakingStatus.idle);
    });
  });

  group('MatchmakingOverlayHost', () {
    testWidgets('shows the chip everywhere but the waiting screen', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.textContaining('Finding a game'), findsNothing);

      await h.notifier.start();
      await _settle(tester);
      expect(find.textContaining('Finding a game · 0:'), findsOneWidget);

      h.router.push('/lobby/l1');
      await _settle(tester);
      expect(find.textContaining('Finding a game · 0:'), findsNothing);
      expect(find.text('Cancel search'), findsOneWidget);

      h.router.pop();
      h.router.push('/daily-puzzle');
      await _settle(tester);
      expect(find.textContaining('Finding a game · 0:'), findsOneWidget);
      expect(h.rest.left, isEmpty);
      h.notifier.reset(); // Stops the poll timer.
    });

    testWidgets('offers a found game over a local one, and Join opens it', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.router.push('/game/local_1');
      await _settle(tester);

      h.socket.push!(_gameFound());
      await _settle(tester);
      expect(find.text('game local_1'), findsOneWidget);
      expect(find.text('Match found — Molly'), findsOneWidget);

      await tester.tap(find.text('Join'));
      await _settle(tester);
      expect(find.text('game g1'), findsOneWidget);
      expect(find.text('Match found — Molly'), findsNothing);
      expect(h.state.status, MatchmakingStatus.idle);
    });

    testWidgets('opening the game another way clears the banner', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.socket.push!(_gameFound());
      h.router.go('/game/g1');
      await _settle(tester);

      expect(h.state.status, MatchmakingStatus.idle);
    });

    testWidgets('an expired search can be started again', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.rest.lobby = null;
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester);
      expect(find.text('Search expired'), findsOneWidget);

      h.rest.lobby = _waiting();
      await tester.tap(find.text('Search again'));
      await _settle(tester);
      expect(h.state.status, MatchmakingStatus.searching);
      expect(h.rest.quickMatchCalls, 2);
      h.notifier.reset(); // Stops the poll timer.
    });
  });

  group('LobbyWaitingScreen', () {
    testWidgets('back keeps searching', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.router.push('/lobby/l1');
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await _settle(tester);

      expect(find.text('screen /'), findsOneWidget);
      expect(h.state.status, MatchmakingStatus.searching);
      expect(h.rest.left, isEmpty);
      h.notifier.reset(); // Stops the poll timer.
    });

    testWidgets('Cancel search leaves the queue', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.router.push('/lobby/l1');
      await _settle(tester);
      await tester.tap(find.text('Cancel search'));
      await _settle(tester);

      expect(find.text('screen /'), findsOneWidget);
      expect(h.rest.left, ['l1']);
    });

    testWidgets('a found match opens by itself', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.notifier.start();
      h.router.push('/lobby/l1');
      await _settle(tester);
      h.socket.push!(_gameFound());
      await _settle(tester);

      expect(find.text('game g1'), findsOneWidget);
      expect(h.state.status, MatchmakingStatus.idle);
    });

    testWidgets('leaving any other lobby still gives up the seat', (
      tester,
    ) async {
      final h = _Harness();
      h.rest.lobby = _waiting('private').copyWith(inviteCode: 'CRIB-ABCD');
      await h.pump(tester);
      h.router.push('/lobby/private');
      await _settle(tester);
      expect(find.text('Private game'), findsOneWidget);

      await tester.tap(find.text('Leave'));
      await _settle(tester);
      expect(h.rest.left, ['private']);
    });
  });
}
