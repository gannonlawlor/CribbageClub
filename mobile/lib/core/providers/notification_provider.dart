import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_provider.dart';
import '../models/friend.dart';

/// Friend requests and challenges still waiting for an answer, for the Friends
/// screen and the profile's Friends row. Reading a notification doesn't change
/// this. For how many notifications are new to the player, see
/// `unreadNotificationCountProvider`.
final notificationCountProvider = FutureProvider.autoDispose<NotificationCount>(
  (ref) async {
    final restClient = ref.read(restClientProvider);
    return restClient.getNotificationCount();
  },
);
