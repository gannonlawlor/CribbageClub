import 'package:flutter/material.dart';

import '../../config/theme/app_colors.dart';
import '../../core/models/achievement.dart';
import '../../core/models/notification.dart';
import '../../features/profile/widgets/achievements_section.dart'
    show tierColor;
import '../widgets/notification_banner.dart';

/// How a notification reads and where it leads, for the feed and for banners.
extension NotificationDisplay on AppNotification {
  /// The other player. Which field they are in depends on the type.
  String get _player {
    for (final field in const [
      'fromDisplayName',
      'fromUsername',
      'displayName',
      'username',
      'byUsername',
      'opponentName',
    ]) {
      final value = payload[field];
      if (value is String && value.isNotEmpty) return value;
    }
    return 'A player';
  }

  List<Map<String, dynamic>> get _achievements {
    final value = payload['achievements'];
    return value is List
        ? value.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  /// One line for the feed.
  String get title {
    switch (type) {
      case NotificationType.friendRequest:
        return '$_player sent you a friend request';
      case NotificationType.friendAccepted:
        return '$_player accepted your friend request';
      case NotificationType.challengeReceived:
        return 'Challenge from $_player';
      case NotificationType.challengeDeclined:
        return '$_player declined your challenge';
      case NotificationType.challengeCancelled:
        return 'A challenge was cancelled';
      case NotificationType.gameFound:
        return 'Your game against $_player has started';
      case NotificationType.achievementUnlocked:
        final names = _achievements.map((a) => a['name']).join(', ');
        return _achievements.length > 1
            ? '${_achievements.length} achievements — $names'
            : 'Achievement — $names';
      case NotificationType.unknown:
        return 'New notification';
    }
  }

  IconData get icon => switch (type) {
    NotificationType.friendRequest => Icons.person_add_alt,
    NotificationType.friendAccepted => Icons.people_outline,
    NotificationType.challengeReceived ||
    NotificationType.challengeDeclined ||
    NotificationType.challengeCancelled => Icons.style_outlined,
    NotificationType.gameFound => Icons.play_arrow_rounded,
    NotificationType.achievementUnlocked => Icons.emoji_events,
    NotificationType.unknown => Icons.notifications_none,
  };

  Color color(AppColors colors) {
    if (type != NotificationType.achievementUnlocked) return colors.accent;
    final tier = _achievements.firstOrNull?['tier'];
    return tierColor(
      AchievementTier.values.firstWhere(
        (t) => t.name.toUpperCase() == tier,
        orElse: () => AchievementTier.bronze,
      ),
      colors,
    );
  }

  /// Where it leads, the same as tapping its push. See
  /// `PushNotificationService`.
  String? get route => switch (type) {
    NotificationType.friendRequest ||
    NotificationType.friendAccepted ||
    NotificationType.challengeReceived ||
    NotificationType.challengeDeclined ||
    NotificationType.challengeCancelled => '/friends',
    NotificationType.gameFound =>
      payload['gameId'] is String ? '/game/${payload['gameId']}' : null,
    NotificationType.achievementUnlocked => '/me',
    NotificationType.unknown => null,
  };

  /// The banner announcing this, or null for types that have none here.
  /// Achievements get theirs from `AchievementSyncService`.
  BannerItem? toBanner({VoidCallback? onTap}) {
    final (String, String, String)? text = switch (type) {
      NotificationType.friendRequest => (
        'FRIEND REQUEST',
        _player,
        'Sent you a friend request',
      ),
      NotificationType.friendAccepted => (
        'FRIEND REQUEST',
        _player,
        'Accepted your friend request',
      ),
      NotificationType.challengeReceived => (
        'CHALLENGE',
        _player,
        'Challenged you to a game',
      ),
      NotificationType.challengeDeclined => (
        'CHALLENGE',
        _player,
        'Declined your challenge',
      ),
      NotificationType.challengeCancelled => (
        'CHALLENGE',
        'Challenge cancelled',
        'It is no longer open',
      ),
      NotificationType.gameFound => (
        'GAME READY',
        _player,
        'Your game has started',
      ),
      NotificationType.achievementUnlocked || NotificationType.unknown => null,
    };
    if (text == null) return null;
    final (kicker, title, subtitle) = text;
    return BannerItem(
      key: '${type.name}-${id.isEmpty ? payload : id}',
      kicker: kicker,
      title: title,
      subtitle: subtitle,
      icon: icon,
      color: color,
      route: route,
      onTap: onTap,
    );
  }
}
