import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/constants.dart';
import '../../config/routes.dart';
import '../../features/daily_puzzle/state/puzzle_provider.dart';
import '../auth/auth_provider.dart';
import '../providers/push_notification_provider.dart';
import 'achievement_service.dart';
import 'local_game_history_provider.dart';

final accountDeletionServiceProvider = Provider<AccountDeletionService>(
  (ref) => AccountDeletionService(ref),
);

/// Deletes the signed-in account, then forgets it on this device.
class AccountDeletionService {
  final Ref _ref;

  /// Account whose deletion was sent but never answered.
  String? _unconfirmedUserId;

  AccountDeletionService(this._ref);

  /// Throws the [DioException] if the server refuses; nothing changes then.
  Future<void> deleteAccount(String? password) async {
    final userId = _ref.read(authProvider).userId;
    if (userId == null) return;

    try {
      await _ref.read(restClientProvider).deleteAccount(password);
    } on DioException catch (e) {
      // If an earlier attempt worked but its reply was lost, the token is dead.
      final alreadyDeleted =
          _unconfirmedUserId == userId && e.response?.statusCode == 401;
      if (!alreadyDeleted) {
        if (e.response == null) _unconfirmedUserId = userId;
        rethrow;
      }
    }

    // The account is gone, so nothing past here may look like a failure.
    _ref.read(pushNotificationServiceProvider).forgetDevice();
    try {
      await clearAccountData(userId);
    } catch (e) {
      debugPrint('[AccountDeletion] Failed to clear local data: $e');
    }
    await _ref.read(authProvider.notifier).logout();
    _ref.invalidate(localGameHistoryProvider);
    _ref.invalidate(persistedGameStateProvider);
    _ref.invalidate(activeLocalGameProvider);
    _ref.invalidate(dailyPuzzleProvider);
    _ref.read(routerProvider).go('/login');
  }
}

/// Removes everything on this device that came from playing as [userId]. Saved
/// games have to go too: they hold the player's name, and the next account to
/// sign in would upload them as its own. App preferences are kept.
@visibleForTesting
Future<void> clearAccountData(String userId) async {
  const prefixes = ['local_game_', 'analysis_', 'daily_puzzle_'];
  final keys = {
    'local_active_game',
    'pending_analysis_uploads',
    AppConstants.emailPromptDismissedAtKey,
    AchievementSyncService.celebratedKey(userId),
  };
  final prefs = await SharedPreferences.getInstance();
  for (final key in prefs.getKeys()) {
    if (keys.contains(key) || prefixes.any(key.startsWith)) {
      await prefs.remove(key);
    }
  }
}
