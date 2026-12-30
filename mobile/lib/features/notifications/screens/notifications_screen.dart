import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/models/notification.dart';
import '../../../core/providers/notifications_provider.dart';
import '../../../shared/utils/navigation.dart';
import '../../../shared/utils/notification_display.dart';
import '../../../shared/widgets/cc_screen.dart';
import '../../../shared/widgets/cc_swipe_back.dart';

/// Everything that has happened to the player, newest first.
///
/// Looking at it is reading it: opening the screen marks everything read, and
/// what was new stays highlighted for the visit.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _scroll = ScrollController();

  /// What was unread when this visit first showed it.
  final _newIds = <String>{};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) {
        ref.read(notificationsProvider.notifier).loadMore();
      }
    });
    scheduleMicrotask(_open);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (!mounted) return;
    await ref.read(notificationsProvider.notifier).refresh();
    if (!mounted || ref.read(notificationsProvider).failed) return;
    _loaded = true;
    _markSeen();
    // Also covers unread ones too far back to be on the first page.
    ref.read(notificationsProvider.notifier).markAllRead();
  }

  /// Marks what is on screen read, if any of it is new.
  void _markSeen() {
    if (!mounted || !_loaded) return;
    final fresh = ref
        .read(notificationsProvider)
        .items
        .where((item) => item.readAt == null && !_newIds.contains(item.id))
        .map((item) => item.id)
        .toList();
    if (fresh.isEmpty) return;
    _newIds.addAll(fresh);
    ref.read(notificationsProvider.notifier).markAllRead();
  }

  Future<void> _follow(String route) async {
    // Tabs replace this screen; anything else comes back to it.
    if (route == '/me') return context.go(route);
    await context.push(route);
    _markSeen();
  }

  /// Items with a caption before each group.
  List<Object> _grouped(List<AppNotification> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekAgo = DateTime(now.year, now.month, now.day - 6);
    final rows = <Object>[];
    String? current;
    for (final item in items) {
      final at = item.createdAt.toLocal();
      final group = !at.isBefore(today)
          ? 'Today'
          : !at.isBefore(weekAgo)
          ? 'This week'
          : 'Earlier';
      if (group != current) rows.add(current = group);
      rows.add(item);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final feed = ref.watch(notificationsProvider);

    // Things that arrive while the player is looking are read too.
    ref.listen(notificationsProvider, (_, _) {
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        scheduleMicrotask(_markSeen);
      }
    });

    return CcSwipeBack(
      onBack: () => context.backOrHome(),
      child: Scaffold(
        backgroundColor: colors.scaffoldBg,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  CcScreenHeader(
                    title: 'Notifications',
                    onBack: () => context.backOrHome(),
                  ),
                  Expanded(child: _body(colors, feed)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppColors colors, NotificationsState feed) {
    if (feed.items.isEmpty && feed.failed && !feed.isLoading) {
      return CcMessage(
        title: 'Notifications didn\'t load',
        detail: 'Check your connection and try again.',
        action: 'Try again',
        onAction: _open,
      );
    }
    if (feed.items.isEmpty && !_loaded) {
      return Center(child: CircularProgressIndicator(color: colors.accent));
    }

    final rows = _grouped(feed.items);
    return RefreshIndicator(
      color: colors.accent,
      onRefresh: _open,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (rows.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'Nothing yet.',
                  style: TextStyle(color: colors.textTertiary, fontSize: 15),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.builder(
                itemCount: rows.length + (feed.isLoadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == rows.length) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.textTertiary,
                          ),
                        ),
                      ),
                    );
                  }
                  final row = rows[index];
                  if (row is! AppNotification) {
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        2,
                        index == 0 ? 4 : 18,
                        2,
                        6,
                      ),
                      child: CcSectionCaption(row as String),
                    );
                  }
                  final route = row.route;
                  return _NotificationRow(
                    key: ValueKey(row.id),
                    notification: row,
                    isNew: row.readAt == null || _newIds.contains(row.id),
                    onTap: route == null ? null : () => _follow(route),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  final AppNotification notification;
  final bool isNew;
  final VoidCallback? onTap;

  const _NotificationRow({
    super.key,
    required this.notification,
    required this.isNew,
    required this.onTap,
  });

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String get _when {
    final at = notification.createdAt.toLocal();
    final age = DateTime.now().difference(at);
    if (age.inMinutes < 1) return 'just now';
    if (age.inHours < 1) return '${age.inMinutes}m ago';
    if (age.inDays < 1) return '${age.inHours}h ago';
    if (age.inDays < 7) return '${age.inDays}d ago';
    return '${_months[at.month - 1]} ${at.day}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final color = notification.color(colors);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(notification.icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isNew ? colors.textPrimary : colors.textSecondary,
                      fontSize: 14,
                      fontWeight: isNew ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _when,
                    style: TextStyle(
                      color: colors.textTertiary,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (isNew) ...[
              const SizedBox(width: 10),
              Semantics(
                label: 'New',
                child: Container(
                  key: ValueKey('new-${notification.id}'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
