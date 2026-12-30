import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/providers/notifications_provider.dart';
import '../../../shared/widgets/unread_dot.dart';

/// Opens the notification center, with a dot when something is unread.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => context.push('/notifications'),
      icon: UnreadDot(
        show: ref.watch(unreadNotificationCountProvider) > 0,
        child: Icon(
          Icons.notifications_none,
          size: 22,
          color: context.appColors.textSecondary,
        ),
      ),
    );
  }
}
