import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/routes.dart';
import '../../config/theme/app_colors.dart';

/// What one banner says and where tapping it goes.
class BannerItem {
  /// Identifies the event, so it can't be queued twice.
  final String key;

  /// Small label above the title, in capitals.
  final String kicker;
  final String title;
  final String subtitle;
  final IconData icon;

  /// Icon tint. Given the palette because items are created outside the tree.
  final Color Function(AppColors colors) color;

  /// Draws a custom leading icon with the resolved [color] in place of [icon].
  /// It is centred in a 38px tile; 22px suits it.
  final Widget Function(Color color)? leading;

  /// Where a tap goes. Without one it only dismisses.
  final String? route;

  /// Extra work for a tap, done before going to [route].
  final VoidCallback? onTap;

  const BannerItem({
    required this.key,
    required this.kicker,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.leading,
    this.route,
    this.onTap,
  });
}

/// FIFO of banners waiting to be shown. The host shows the head of the queue
/// and pops it when its banner dismisses, so simultaneous events play one
/// after another instead of stacking.
class NotificationBannerQueue extends StateNotifier<List<BannerItem>> {
  NotificationBannerQueue() : super(const []);

  void enqueue(Iterable<BannerItem> items) {
    final pending = state.map((item) => item.key).toSet();
    state = [...state, ...items.where((item) => pending.add(item.key))];
  }

  void popCurrent() {
    if (state.isNotEmpty) state = state.sublist(1);
  }

  void clear() => state = const [];
}

final notificationBannerQueueProvider =
    StateNotifierProvider<NotificationBannerQueue, List<BannerItem>>(
      (ref) => NotificationBannerQueue(),
    );

/// App-wide overlay host: slides the current banner down from the top edge,
/// holds it, and slides it away. Sits above the router in [MaterialApp]'s
/// builder Stack so it survives navigation.
class NotificationBannerHost extends ConsumerWidget {
  const NotificationBannerHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(notificationBannerQueueProvider);
    if (queue.isEmpty) return const SizedBox.shrink();
    final item = queue.first;
    return _NotificationBanner(
      // Keyed so a new head restarts the entrance animation.
      key: ValueKey(item.key),
      item: item,
      onTap: () {
        item.onTap?.call();
        final route = item.route;
        if (route != null) ref.read(routerProvider).go(route);
      },
      onDismissed: () =>
          ref.read(notificationBannerQueueProvider.notifier).popCurrent(),
    );
  }
}

class _NotificationBanner extends StatefulWidget {
  final BannerItem item;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  const _NotificationBanner({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDismissed,
  });

  @override
  State<_NotificationBanner> createState() => _NotificationBannerState();
}

class _NotificationBannerState extends State<_NotificationBanner>
    with SingleTickerProviderStateMixin {
  static const _holdFor = Duration(milliseconds: 3500);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final Animation<Offset> _slide =
      Tween(begin: const Offset(0, -1.2), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      );
  Timer? _holdTimer;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _holdTimer = Timer(_holdFor, _dismiss);
  }

  Future<void> _dismiss() async {
    // Dismissing twice would take the next banner down as well.
    if (_dismissing) return;
    _dismissing = true;
    _holdTimer?.cancel();
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final item = widget.item;
    final color = item.color(colors);
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTap: () {
            if (_dismissing) return;
            _dismiss();
            widget.onTap();
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              decoration: BoxDecoration(
                color: colors.surfaceChrome,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.borderStrong),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child:
                          item.leading?.call(color) ??
                          Icon(item.icon, color: color, size: 22),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.kicker,
                          style: TextStyle(
                            color: colors.textTertiary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
