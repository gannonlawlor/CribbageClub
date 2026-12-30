import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/routes.dart';
import '../../features/game/state/game_providers.dart';
import '../../features/lobby/state/matchmaking_provider.dart';
import '../../shared/utils/notification_display.dart';
import '../../shared/widgets/notification_banner.dart';
import '../api/rest_client.dart';
import '../api/websocket_client.dart';
import '../auth/auth_provider.dart';
import '../models/notification.dart';
import '../services/achievement_service.dart';
import 'app_lifecycle_provider.dart';
import 'notification_provider.dart';

class NotificationsState {
  /// Newest first.
  final List<AppNotification> items;

  /// Across the whole feed, not just the loaded [items].
  final int unreadCount;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;

  /// Whether the last refresh failed.
  final bool failed;

  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.failed = false,
  });

  NotificationsState copyWith({
    List<AppNotification>? items,
    int? unreadCount,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    bool? failed,
  }) => NotificationsState(
    items: items ?? this.items,
    unreadCount: unreadCount ?? this.unreadCount,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    failed: failed ?? this.failed,
  );
}

/// The player's notification feed, app-wide.
///
/// The server's list is the source of truth. The socket only makes it feel
/// live: it doesn't replay what was missed while it was down, which includes
/// all the time the app spends in the background, so every (re)connect
/// fetches the list again.
class NotificationsNotifier extends StateNotifier<NotificationsState> {
  final RestClient _restClient;
  final WebSocketClient _wsClient;
  final AuthState Function() _auth;
  final AppLifecycleState Function() _lifecycle;

  /// Offers a GAME_FOUND message to matchmaking, which has its own banner.
  /// Returns whether it needs one here instead.
  final bool Function(Map<String, dynamic> json) _handleGameFound;
  final void Function(BannerItem banner) _showBanner;
  final void Function() _onAchievement;

  /// Called when friend requests or challenges changed.
  final void Function() _onSocialChange;

  bool _started = false;

  /// Bumped when the signed-in user changes, to drop replies meant for the
  /// previous one.
  int _session = 0;

  Future<void>? _refreshing;

  /// Set when something changed after the running refresh asked the server.
  bool _stale = false;

  /// Completes when the server has every mark-as-read sent so far.
  Future<void> _marking = Future.value();

  NotificationsNotifier({
    required RestClient restClient,
    required WebSocketClient wsClient,
    required AuthState Function() auth,
    required AppLifecycleState Function() lifecycle,
    required bool Function(Map<String, dynamic> json) handleGameFound,
    required void Function(BannerItem banner) showBanner,
    required void Function() onAchievement,
    required void Function() onSocialChange,
  }) : _restClient = restClient,
       _wsClient = wsClient,
       _auth = auth,
       _lifecycle = lifecycle,
       _handleGameFound = handleGameFound,
       _showBanner = showBanner,
       _onAchievement = onAchievement,
       _onSocialChange = onSocialChange,
       super(const NotificationsState());

  /// Goes live for whoever is signed in, now and from here on. Until `App`
  /// calls this the feed stays empty and offline.
  void start() {
    if (_started) return;
    _started = true;
    _wsClient.addStatusListener(_onConnectionStatus);
    _goLive();
  }

  void _goLive() {
    if (!mounted || !_started || !_auth().isLoggedIn) return;
    _wsClient.subscribeToNotifications(onNotification: handleMessage);
    connect();
    refresh();
  }

  /// Brings the socket up, except in the background, where it has to stay
  /// down for the server to send pushes.
  void connect() {
    if (!_started ||
        !_auth().isLoggedIn ||
        _lifecycle() == AppLifecycleState.paused) {
      return;
    }
    _wsClient.connectIfNeeded();
  }

  /// Starts over for a different user, or none.
  void onUserChanged() {
    _session++;
    state = const NotificationsState();
    // Matchmaking resets the socket on this same change, which would undo
    // subscribing right now.
    scheduleMicrotask(_goLive);
  }

  void _onConnectionStatus(ConnectionStatus status) {
    if (status == ConnectionStatus.connected) refresh();
  }

  /// Handles a message from the user notification queue.
  void handleMessage(Map<String, dynamic> json) {
    if (!mounted || json['type'] is! String) return;
    final id = json['id'] as String?;
    final timestamp = json['timestamp'];
    final notification = AppNotification.fromJson({
      'id': id ?? '',
      'type': json['type'],
      'payload': json,
      'refId': json['friendshipId'] ?? json['lobbyId'],
      'createdAt':
          (timestamp is int
                  ? DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true)
                  : DateTime.now().toUtc())
              .toIso8601String(),
    });

    // Only stored notifications have an id, and belong in the feed.
    if (id != null) _add(notification);

    switch (notification.type) {
      case NotificationType.gameFound:
        if (!_handleGameFound(json)) return;
      case NotificationType.achievementUnlocked:
        _onAchievement();
      case NotificationType.challengeCancelled:
        _onSocialChange();
        // The server marked the challenge itself as read.
        refresh();
      case NotificationType.friendRequest:
      case NotificationType.friendAccepted:
      case NotificationType.challengeReceived:
      case NotificationType.challengeDeclined:
        _onSocialChange();
      case NotificationType.unknown:
        break;
    }

    final banner = notification.toBanner(
      onTap: id == null ? null : () => markRead(id),
    );
    if (banner != null) _showBanner(banner);
  }

  void _add(AppNotification notification) {
    _stale = true;
    if (state.items.any((item) => item.id == notification.id)) return;
    state = state.copyWith(
      items: [notification, ...state.items],
      unreadCount: state.unreadCount + 1,
    );
  }

  /// Fetches the newest page and the unread count.
  Future<void> refresh() {
    _stale = true;
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    while (_stale && mounted && _started && _auth().isLoggedIn) {
      final session = _session;
      state = state.copyWith(isLoading: true);
      await _marking;
      _stale = false;
      try {
        final (page, unreadCount) = await (
          _restClient.getNotifications(),
          _restClient.getUnreadNotificationCount(),
        ).wait;
        if (!mounted) return;
        // Something newer happened meanwhile, so this answer is out of date.
        if (_stale || session != _session) {
          _stale = true;
          continue;
        }
        _merge(page, unreadCount);
      } catch (e) {
        debugPrint('[Notifications] Refresh failed: $e');
        if (!mounted) return;
        if (session != _session) {
          _stale = true;
          continue;
        }
        state = state.copyWith(isLoading: false, failed: true);
        return;
      }
    }
  }

  void _merge(NotificationPage page, int unreadCount) {
    // Older pages already loaded are kept only if this one reaches them.
    // Otherwise there would be a gap in between.
    final joint = page.hasMore
        ? state.items.indexWhere((item) => item.id == page.items.last.id)
        : -1;
    final older = joint < 0
        ? const <AppNotification>[]
        : state.items.sublist(joint + 1);
    state = state.copyWith(
      items: [...page.items, ...older],
      unreadCount: unreadCount,
      hasMore: older.isEmpty ? page.hasMore : state.hasMore,
      isLoading: false,
      failed: false,
    );
  }

  /// Loads the page after the last item.
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.items.isEmpty) return;
    final session = _session;
    final last = state.items.last;
    state = state.copyWith(isLoadingMore: true);
    NotificationPage? page;
    try {
      page = await _restClient.getNotifications(
        before: last.createdAt,
        beforeId: last.id,
      );
    } catch (e) {
      debugPrint('[Notifications] Loading more failed: $e');
    }
    if (!mounted || session != _session) return;
    // A refresh may have replaced the list this page follows on from.
    if (page == null || state.items.lastOrNull?.id != last.id) {
      state = state.copyWith(isLoadingMore: false);
      return;
    }
    state = state.copyWith(
      items: [...state.items, ...page.items],
      hasMore: page.hasMore,
      isLoadingMore: false,
    );
  }

  Future<void> markRead(String id) {
    final isUnread = state.items.any(
      (item) => item.id == id && item.readAt == null,
    );
    return _mark(
      (item) => item.id == id,
      unreadCount: state.unreadCount - (isUnread ? 1 : 0),
      send: () => _restClient.markNotificationRead(id),
    );
  }

  Future<void> markAllRead() async {
    if (state.unreadCount == 0 &&
        state.items.every((item) => item.readAt != null)) {
      return;
    }
    await _mark(
      (_) => true,
      unreadCount: 0,
      send: _restClient.markAllNotificationsRead,
    );
  }

  /// Marks matching items read here at once, then on the server.
  Future<void> _mark(
    bool Function(AppNotification) matches, {
    required int unreadCount,
    required Future<void> Function() send,
  }) async {
    final now = DateTime.now().toUtc();
    _stale = true;
    state = state.copyWith(
      unreadCount: unreadCount < 0 ? 0 : unreadCount,
      items: [
        for (final item in state.items)
          item.readAt == null && matches(item)
              ? item.copyWith(readAt: now)
              : item,
      ],
    );

    var sent = true;
    final previous = _marking;
    final sending = send().catchError((Object e) {
      debugPrint('[Notifications] Marking read failed: $e');
      sent = false;
    });
    _marking = previous.then((_) => sending);
    await _marking;
    // Go back to what the server says.
    if (!sent && mounted) await refresh();
  }

  @override
  void dispose() {
    _wsClient.removeStatusListener(_onConnectionStatus);
    super.dispose();
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
      String location() {
        final matches = ref
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration;
        return matches.isEmpty ? '/' : matches.last.matchedLocation;
      }

      final notifier = NotificationsNotifier(
        restClient: ref.read(restClientProvider),
        wsClient: ref.read(webSocketClientProvider),
        auth: () => ref.read(authProvider),
        lifecycle: () => ref.read(appLifecycleProvider),
        handleGameFound: (json) {
          ref.read(matchmakingProvider.notifier).handleNotification(json);
          // Still searching means the game came from another lobby of theirs,
          // such as an accepted challenge, which matchmaking doesn't announce.
          // Being on its screen already is announcement enough.
          final here = location();
          return ref.read(matchmakingProvider).status ==
                  MatchmakingStatus.searching &&
              here != '/lobby/${json['lobbyId']}' &&
              here != '/game/${json['gameId']}';
        },
        showBanner: (banner) => ref
            .read(notificationBannerQueueProvider.notifier)
            .enqueue([banner]),
        // The sync shows the banner, and remembers which ones it has shown. A
        // game syncs by itself once it is over; doing it sooner could give the
        // result away before the last count has played out.
        onAchievement: () {
          if (location().startsWith('/game/')) return;
          ref.read(achievementSyncServiceProvider).sync();
        },
        onSocialChange: () => ref.invalidate(notificationCountProvider),
      );

      ref.listen<AuthState>(authProvider, (previous, next) {
        if (previous?.userId == next.userId) return;
        ref.read(notificationBannerQueueProvider.notifier).clear();
        notifier.onUserChanged();
      });
      ref.listen<AppLifecycleState>(appLifecycleProvider, (_, next) {
        if (next == AppLifecycleState.resumed) notifier.connect();
      });
      return notifier;
    });

/// How many notifications the player hasn't seen, for badges. Friend requests
/// and challenges waiting for an answer are counted separately, by
/// `notificationCountProvider`.
final unreadNotificationCountProvider = Provider<int>(
  (ref) => ref.watch(notificationsProvider.select((s) => s.unreadCount)),
);
