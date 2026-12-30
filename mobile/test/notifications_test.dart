import 'dart:async';

import 'package:cribbage_club/config/routes.dart';
import 'package:cribbage_club/config/theme/app_colors.dart';
import 'package:cribbage_club/config/theme/theme_provider.dart';
import 'package:cribbage_club/core/api/rest_client.dart';
import 'package:cribbage_club/core/api/websocket_client.dart';
import 'package:cribbage_club/core/auth/auth_provider.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:cribbage_club/core/models/friend.dart';
import 'package:cribbage_club/core/models/join_by_code_result.dart';
import 'package:cribbage_club/core/models/lobby.dart';
import 'package:cribbage_club/core/models/notification.dart';
import 'package:cribbage_club/core/providers/app_lifecycle_provider.dart';
import 'package:cribbage_club/core/providers/notification_provider.dart';
import 'package:cribbage_club/core/providers/notifications_provider.dart';
import 'package:cribbage_club/core/services/achievement_service.dart';
import 'package:cribbage_club/core/services/platform_achievements.dart';
import 'package:cribbage_club/features/game/state/game_providers.dart';
import 'package:cribbage_club/features/lobby/state/matchmaking_provider.dart';
import 'package:cribbage_club/features/lobby/widgets/matchmaking_overlay.dart';
import 'package:cribbage_club/features/notifications/screens/notifications_screen.dart';
import 'package:cribbage_club/shared/widgets/cc_bottom_nav.dart';
import 'package:cribbage_club/shared/widgets/notification_banner.dart';
import 'package:cribbage_club/shared/widgets/unread_dot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server-side feed: serves pages of [rows], newest first.
class _FakeRest extends RestClient {
  _FakeRest() : super(authService: AuthService());

  List<AppNotification> rows = [];
  int feedCalls = 0;
  int markAllCalls = 0;
  int countCalls = 0;
  final markedRead = <String>[];
  bool offline = false;

  /// While set, feed requests answer with what was there when they were made,
  /// but only once this completes.
  Completer<void>? hold;

  void _requireOnline() {
    if (offline) throw Exception('offline');
  }

  @override
  Future<NotificationPage> getNotifications({
    DateTime? before,
    String? beforeId,
    int limit = 30,
  }) async {
    feedCalls++;
    _requireOnline();
    final start = beforeId == null
        ? 0
        : rows.indexWhere((row) => row.id == beforeId) + 1;
    final page = NotificationPage(
      items: rows.skip(start).take(limit).toList(),
      hasMore: rows.length > start + limit,
    );
    await hold?.future;
    return page;
  }

  @override
  Future<int> getUnreadNotificationCount() async {
    _requireOnline();
    final unread = rows.where((row) => row.readAt == null).length;
    await hold?.future;
    return unread;
  }

  @override
  Future<void> markNotificationRead(String id) async {
    _requireOnline();
    markedRead.add(id);
    _read((row) => row.id == id);
  }

  @override
  Future<void> markAllNotificationsRead() async {
    markAllCalls++;
    _requireOnline();
    _read((_) => true);
  }

  void _read(bool Function(AppNotification) matches) => rows = [
    for (final row in rows)
      matches(row) ? row.copyWith(readAt: DateTime.now()) : row,
  ];

  @override
  Future<NotificationCount> getNotificationCount() async {
    countCalls++;
    return const NotificationCount();
  }

  @override
  Future<JoinByCodeResult> quickMatch() async => JoinByCodeResult(
    lobby: Lobby(
      id: 'l1',
      name: 'Quick Game',
      createdAt: DateTime.now().toIso8601String(),
    ),
  );
}

class _FakeSocket extends WebSocketClient {
  _FakeSocket() : super(authService: AuthService());

  final _notificationListeners = <void Function(Map<String, dynamic>)>{};
  final _statusListeners = <void Function(ConnectionStatus)>[];
  int connects = 0;

  void push(Map<String, dynamic> json) {
    for (final listener in [..._notificationListeners]) {
      listener(json);
    }
  }

  void emit(ConnectionStatus status) {
    for (final listener in [..._statusListeners]) {
      listener(status);
    }
  }

  bool get isSubscribed => _notificationListeners.isNotEmpty;

  @override
  Future<void> connectIfNeeded() async => connects++;

  @override
  void subscribeToNotifications({
    required void Function(Map<String, dynamic>) onNotification,
  }) => _notificationListeners.add(onNotification);

  @override
  void addStatusListener(void Function(ConnectionStatus) listener) =>
      _statusListeners.add(listener);

  @override
  void removeStatusListener(void Function(ConnectionStatus) listener) =>
      _statusListeners.remove(listener);

  @override
  void reset() => _notificationListeners.clear();
}

class _FakeAchievementSync extends AchievementSyncService {
  _FakeAchievementSync(Ref ref) : super(ref, PlatformAchievements());

  int syncs = 0;

  @override
  Future<void> sync() async => syncs++;
}

AppNotification _row(
  String id, {
  NotificationType type = NotificationType.friendRequest,
  Map<String, dynamic> payload = const {'fromUsername': 'gannon'},
  Duration age = Duration.zero,
  bool read = false,
  String? refId,
}) {
  final at = DateTime.now().toUtc().subtract(age);
  return AppNotification(
    id: id,
    type: type,
    payload: payload,
    refId: refId,
    createdAt: at,
    readAt: read ? at : null,
  );
}

Map<String, dynamic> _requestFrame(String id) => {
  'type': 'FRIEND_REQUEST',
  'id': id,
  'friendshipId': 'f-$id',
  'fromUserId': 'g',
  'fromUsername': 'gannon',
  'fromDisplayName': null,
  'timestamp': DateTime.now().millisecondsSinceEpoch,
};

Map<String, dynamic> _gameFound({String gameId = 'g1', String? lobbyId}) => {
  'type': 'GAME_FOUND',
  'gameId': gameId,
  'opponentName': 'Molly',
  'lobbyId': lobbyId,
  'timestamp': 1,
};

class _Harness {
  final rest = _FakeRest();
  final socket = _FakeSocket();
  late final _FakeAchievementSync achievements;
  late final GoRouter router;
  late final ProviderContainer container;

  _Harness({bool signedIn = true}) {
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Text('screen /'),
            bottomNavigationBar: CcBottomNav(active: CcTab.play),
          ),
        ),
        for (final path in ['/friends', '/me'])
          GoRoute(path: path, builder: (_, _) => Text('screen $path')),
        GoRoute(
          path: '/game/:id',
          builder: (_, state) => Text('game ${state.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/lobby/:id',
          builder: (_, state) => Text('lobby ${state.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const NotificationsScreen(),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        restClientProvider.overrideWithValue(rest),
        webSocketClientProvider.overrideWithValue(socket),
        routerProvider.overrideWithValue(router),
        achievementSyncServiceProvider.overrideWith(
          (ref) => achievements = _FakeAchievementSync(ref),
        ),
        authProvider.overrideWith(
          (ref) => AuthNotifier(
            AuthService(),
            rest,
            initialAuth: signedIn
                ? const AuthData(token: 't', userId: 'me', username: 'Me')
                : null,
          ),
        ),
      ],
    );
    container.read(achievementSyncServiceProvider);
    addTearDown(container.dispose);
  }

  NotificationsNotifier get notifier =>
      container.read(notificationsProvider.notifier);
  NotificationsState get state => container.read(notificationsProvider);
  List<String> get ids => [for (final item in state.items) item.id];
  List<BannerItem> get banners =>
      container.read(notificationBannerQueueProvider);

  Future<void> start() async {
    notifier.start();
    await pumpEventQueue();
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: buildThemeData(AppThemeMode.classicDark),
          routerConfig: router,
          builder: (_, child) => Stack(
            children: [
              child!,
              const MatchmakingOverlayHost(),
              const NotificationBannerHost(),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }
}

/// Lets routes, requests and banner animations finish, but not the time a
/// banner stays up.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('NotificationsNotifier', () {
    test('loads the feed and goes live on start', () async {
      final h = _Harness();
      h.rest.rows = [_row('a'), _row('b', read: true)];
      await h.start();

      expect(h.ids, ['a', 'b']);
      expect(h.state.unreadCount, 1);
      expect(h.socket.connects, 1);
      expect(h.socket.isSubscribed, isTrue);
    });

    test('stays quiet when signed out', () async {
      final h = _Harness(signedIn: false);
      await h.start();

      expect(h.rest.feedCalls, 0);
      expect(h.socket.connects, 0);
    });

    test('a live message is added once, counted and announced', () async {
      final h = _Harness();
      await h.start();
      h.socket.push(_requestFrame('a'));
      h.socket.push(_requestFrame('a'));

      expect(h.ids, ['a']);
      expect(h.state.unreadCount, 1);
      expect(h.state.items.single.refId, 'f-a');
      expect(h.banners.single.kicker, 'FRIEND REQUEST');
      expect(h.banners.single.title, 'gannon');
    });

    test('a message already in the fetched page is not added again', () async {
      final h = _Harness();
      h.rest.rows = [_row('a')];
      await h.start();
      h.socket.push(_requestFrame('a'));

      expect(h.ids, ['a']);
      expect(h.state.unreadCount, 1);
    });

    test('a message during a fetch survives the older answer', () async {
      final h = _Harness();
      h.rest
        ..rows = [_row('a', read: true)]
        ..hold = Completer();
      await h.start();
      h.rest.rows = [_row('b'), ...h.rest.rows];
      h.socket.push(_requestFrame('b'));
      h.rest.hold!.complete();
      await pumpEventQueue();

      expect(h.ids, ['b', 'a']);
      expect(h.state.unreadCount, 1);
    });

    test('reconnecting picks up what was missed', () async {
      final h = _Harness();
      h.rest.rows = [_row('a', read: true)];
      await h.start();
      h.rest.rows = [_row('b'), ...h.rest.rows];
      h.socket.emit(ConnectionStatus.connected);
      await pumpEventQueue();

      expect(h.ids, ['b', 'a']);
      expect(h.state.unreadCount, 1);
      expect(h.banners, isEmpty, reason: 'only live messages are announced');
    });

    test(
      'a refresh keeps older pages, unless that would leave a gap',
      () async {
        final h = _Harness();
        h.rest.rows = [for (var i = 0; i < 50; i++) _row('$i', read: true)];
        await h.start();
        await h.notifier.loadMore();
        expect(h.state.items, hasLength(50));
        expect(h.state.hasMore, isFalse);

        h.rest.rows = [_row('new'), ...h.rest.rows];
        await h.notifier.refresh();
        expect(h.ids, [for (final row in h.rest.rows) row.id]);

        h.rest.rows = [
          for (var i = 0; i < 40; i++) _row('later$i'),
          ...h.rest.rows,
        ];
        await h.notifier.refresh();
        expect(h.state.items, hasLength(30));
        expect(h.state.hasMore, isTrue);
      },
    );

    test('an unknown type is kept and does not throw', () async {
      final h = _Harness();
      await h.start();
      h.socket.push({'type': 'FROM_THE_FUTURE', 'id': 'x', 'timestamp': 1});
      h.socket.push({'no': 'type'});

      expect(h.state.items.single.type, NotificationType.unknown);
      expect(h.banners, isEmpty);
      expect(
        AppNotification.fromJson({
          'id': 'y',
          'type': 'FROM_THE_FUTURE',
          'payload': {'a': 1},
          'refId': null,
          'createdAt': '2026-01-01T00:00:00.123456Z',
          'readAt': null,
        }).createdAt.microsecond,
        456,
      );
    });

    test('a transient message is announced but not listed', () async {
      final h = _Harness();
      await h.start();
      h.socket.push({
        'type': 'CHALLENGE_DECLINED',
        'lobbyId': 'l',
        'byUserId': 'm',
        'byUsername': 'mia',
        'timestamp': 1,
      });

      expect(h.state.items, isEmpty);
      expect(h.state.unreadCount, 0);
      expect(h.banners.single.title, 'mia');
      expect(h.banners.single.route, '/friends');
    });

    test('a cancelled challenge stops counting as unread', () async {
      final h = _Harness();
      h.rest.rows = [
        _row('c', type: NotificationType.challengeReceived, refId: 'l'),
      ];
      await h.start();
      expect(h.state.unreadCount, 1);

      h.rest._read((row) => row.refId == 'l');
      h.socket.push({'type': 'CHALLENGE_CANCELLED', 'lobbyId': 'l'});
      await pumpEventQueue();
      expect(h.state.unreadCount, 0);
    });

    test('friend and challenge messages update the pending count', () async {
      final h = _Harness();
      final pending = h.container.listen(notificationCountProvider, (_, _) {});
      addTearDown(pending.close);
      await h.start();
      expect(h.rest.countCalls, 1);
      h.socket.push(_requestFrame('a'));
      await pumpEventQueue();

      expect(h.rest.countCalls, 2);
    });

    test('marking read is immediate, and undone if it fails', () async {
      final h = _Harness();
      h.rest.rows = [_row('a'), _row('b'), _row('c', read: true)];
      await h.start();

      final one = h.notifier.markRead('a');
      expect(h.state.unreadCount, 1);
      await one;
      await h.notifier.markRead('c');
      expect(h.state.unreadCount, 1);
      expect(h.rest.markedRead, ['a', 'c']);

      h.rest.offline = true;
      final all = h.notifier.markAllRead();
      expect(h.state.unreadCount, 0);
      await all;
      h.rest.offline = false;
      h.socket.emit(ConnectionStatus.connected);
      await pumpEventQueue();
      expect(h.state.unreadCount, 1);
    });

    testWidgets('achievements are announced by the sync, but not mid-game', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      h.notifier.start();
      await _settle(tester);
      Map<String, dynamic> unlocked(String id) => {
        'type': 'ACHIEVEMENT_UNLOCKED',
        'id': id,
        'achievements': [
          {'key': 'SKUNK', 'name': 'Skunk', 'tier': 'SILVER'},
        ],
        'timestamp': 1,
      };
      h.socket.push(unlocked('a'));
      expect(h.ids, ['a']);
      expect(h.achievements.syncs, 1);
      expect(h.banners, isEmpty);

      h.router.push('/game/g1');
      await _settle(tester);
      h.socket.push(unlocked('b'));
      expect(h.ids.first, 'b');
      expect(h.achievements.syncs, 1);
    });

    test('changing user clears the feed and resubscribes', () async {
      final h = _Harness();
      h.container.read(matchmakingProvider);
      h.rest.rows = [_row('a')];
      await h.start();
      h.socket.push(_requestFrame('b'));
      await h.container.read(authProvider.notifier).logout();
      await pumpEventQueue();

      expect(h.state.items, isEmpty);
      expect(h.state.unreadCount, 0);
      expect(h.banners, isEmpty);
      expect(h.socket.isSubscribed, isFalse);
    });

    test('never opens the socket from the background', () async {
      final h = _Harness();
      final lifecycle = h.container.read(appLifecycleProvider.notifier);
      lifecycle.state = AppLifecycleState.paused;
      await h.start();
      expect(h.socket.connects, 0);

      lifecycle.state = AppLifecycleState.resumed;
      await pumpEventQueue();
      expect(h.socket.connects, 1);
    });
  });

  group('a found game', () {
    testWidgets('is announced once, by matchmaking', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.notifier.start();
      await h.container.read(matchmakingProvider.notifier).start();
      h.socket.push(_gameFound(lobbyId: 'l1'));
      await _settle(tester);

      expect(find.text('Match found — Molly'), findsOneWidget);
      expect(find.text('GAME READY'), findsNothing);
      expect(h.state.items, isEmpty);
    });

    testWidgets('from an accepted challenge is announced without a search', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      h.notifier.start();
      h.socket.push(_gameFound(lobbyId: 'challenge'));
      await _settle(tester);

      expect(find.text('Match found — Molly'), findsOneWidget);
      expect(find.text('GAME READY'), findsNothing);
    });

    testWidgets('from another lobby leaves the search running', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.notifier.start();
      await h.container.read(matchmakingProvider.notifier).start();
      h.socket.push(_gameFound(gameId: 'g2', lobbyId: 'challenge'));
      await _settle(tester);

      expect(find.text('GAME READY'), findsOneWidget);
      expect(find.textContaining('Match found'), findsNothing);
      expect(find.textContaining('Finding a game'), findsOneWidget);

      await tester.tap(find.text('GAME READY'));
      await _settle(tester);
      expect(find.text('game g2'), findsOneWidget);
      h.container.read(matchmakingProvider.notifier).reset(); // Stops polling.
    });

    testWidgets('is not announced on the screen that opens it', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.notifier.start();
      await h.container.read(matchmakingProvider.notifier).start();
      h.router.push('/lobby/private');
      await _settle(tester);
      h.socket.push(_gameFound(gameId: 'g2', lobbyId: 'private'));

      expect(h.banners, isEmpty);
      h.container.read(matchmakingProvider.notifier).reset(); // Stops polling.
    });
  });

  group('NotificationBannerHost', () {
    BannerItem item(String key, {String? route}) => BannerItem(
      key: key,
      kicker: 'KICKER',
      title: 'title $key',
      subtitle: '',
      icon: Icons.star,
      color: (colors) => colors.accent,
      route: route,
    );

    final frames = {
      '/friends': [
        for (final type in [
          'FRIEND_REQUEST',
          'FRIEND_ACCEPTED',
          'CHALLENGE_RECEIVED',
          'CHALLENGE_DECLINED',
          'CHALLENGE_CANCELLED',
        ])
          {'type': type, 'id': type, 'timestamp': 1},
      ],
    };
    for (final MapEntry(key: route, value: messages) in frames.entries) {
      for (final message in messages) {
        testWidgets('tapping ${message['type']} opens $route', (tester) async {
          final h = _Harness();
          await h.pump(tester);
          h.notifier.start();
          await _settle(tester);
          h.socket.push(message);
          await _settle(tester);
          await tester.tap(find.byType(NotificationBannerHost));
          await _settle(tester);

          expect(find.text('screen $route'), findsOneWidget);
          expect(h.banners, isEmpty);
          expect(h.rest.markedRead, [message['type']]);
        });
      }
    }

    testWidgets('a double tap takes down one banner, not two', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.container.read(notificationBannerQueueProvider.notifier).enqueue([
        item('a'),
        item('b'),
      ]);
      await _settle(tester);
      await tester.tap(find.text('title a'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('title a'), warnIfMissed: false);
      await _settle(tester);

      expect(find.text('title b'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await _settle(tester);
      expect(h.banners, isEmpty, reason: 'it leaves by itself');
    });

    testWidgets('draws a custom leading icon in the item\'s color', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      late BuildContext context;
      h.container.read(notificationBannerQueueProvider.notifier).enqueue([
        BannerItem(
          key: 'a',
          kicker: '',
          title: 'a',
          subtitle: '',
          icon: Icons.star,
          color: (colors) => colors.ratingGold,
          leading: (color) => Builder(
            builder: (c) {
              context = c;
              return Icon(Icons.flag, color: color);
            },
          ),
        ),
      ]);
      await _settle(tester);

      expect(find.byIcon(Icons.star), findsNothing);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.flag)).color,
        context.appColors.ratingGold,
      );
      await tester.pump(const Duration(seconds: 4));
      await _settle(tester);
    });
  });

  group('screens', () {
    testWidgets('the nav dot follows the unread count', (tester) async {
      final h = _Harness();
      h.rest.rows = [_row('a')];
      await h.pump(tester);
      expect(find.byKey(UnreadDot.dotKey), findsNothing);

      h.notifier.start();
      await _settle(tester);
      expect(find.byKey(UnreadDot.dotKey), findsOneWidget);

      h.notifier.markAllRead();
      await _settle(tester);
      expect(find.byKey(UnreadDot.dotKey), findsNothing);
    });

    testWidgets('groups by age and reads everything on open', (tester) async {
      final h = _Harness();
      h.rest.rows = [
        _row('a'),
        _row(
          'b',
          type: NotificationType.challengeReceived,
          payload: {'fromUsername': 'mia'},
          age: const Duration(days: 3),
        ),
        _row(
          'c',
          type: NotificationType.achievementUnlocked,
          payload: {
            'achievements': [
              {'key': 'HAND_29', 'name': 'The Perfect Hand', 'tier': 'GOLD'},
            ],
          },
          age: const Duration(days: 30),
          read: true,
        ),
      ];
      await h.pump(tester);
      h.notifier.start();
      await _settle(tester);
      h.router.push('/notifications');
      await _settle(tester);

      expect(find.text('gannon sent you a friend request'), findsOneWidget);
      expect(find.text('Challenge from mia'), findsOneWidget);
      expect(find.text('Achievement — The Perfect Hand'), findsOneWidget);
      for (final caption in ['TODAY', 'THIS WEEK', 'EARLIER']) {
        expect(find.text(caption), findsOneWidget);
      }
      expect(h.state.unreadCount, 0);
      expect(h.rest.markAllCalls, 1);
      // Still highlighted for this visit.
      expect(find.byKey(const ValueKey('new-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-c')), findsNothing);

      // Something arriving while it is open is read as well.
      h.rest.rows = [_row('d'), ...h.rest.rows];
      h.socket.push(_requestFrame('d'));
      await _settle(tester);
      expect(find.byKey(const ValueKey('new-d')), findsOneWidget);
      expect(h.state.unreadCount, 0);
      expect(h.rest.markAllCalls, 2);

      await tester.pump(const Duration(seconds: 4));
      await _settle(tester);
      await tester.tap(find.text('Challenge from mia'));
      await _settle(tester);
      expect(find.text('screen /friends'), findsOneWidget);
    });

    testWidgets('scrolling loads older pages', (tester) async {
      final h = _Harness();
      h.rest.rows = [
        for (var i = 0; i < 45; i++)
          _row('$i', payload: {'fromUsername': 'p$i'}, read: true),
      ];
      await h.pump(tester);
      h.notifier.start();
      h.router.push('/notifications');
      await _settle(tester);
      expect(h.state.items, hasLength(30));

      await tester.scrollUntilVisible(
        find.text('p44 sent you a friend request'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(h.state.items, hasLength(45));
      expect(h.state.hasMore, isFalse);
    });

    testWidgets('empty and offline states', (tester) async {
      final h = _Harness();
      h.rest.offline = true;
      await h.pump(tester);
      h.notifier.start();
      h.router.push('/notifications');
      await _settle(tester);
      expect(find.text('Notifications didn\'t load'), findsOneWidget);

      h.rest.offline = false;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Nothing yet.'), findsOneWidget);
    });
  });
}
