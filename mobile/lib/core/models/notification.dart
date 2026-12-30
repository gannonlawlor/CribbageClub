import 'package:freezed_annotation/freezed_annotation.dart';

part 'notification.freezed.dart';
part 'notification.g.dart';

enum NotificationType {
  @JsonValue('FRIEND_REQUEST')
  friendRequest,
  @JsonValue('FRIEND_ACCEPTED')
  friendAccepted,
  @JsonValue('CHALLENGE_RECEIVED')
  challengeReceived,
  @JsonValue('CHALLENGE_DECLINED')
  challengeDeclined,
  @JsonValue('CHALLENGE_CANCELLED')
  challengeCancelled,
  @JsonValue('GAME_FOUND')
  gameFound,
  @JsonValue('ACHIEVEMENT_UNLOCKED')
  achievementUnlocked,

  /// Something a newer server sends that this version doesn't know about.
  unknown,
}

/// One entry in the notification center, as served by GET /api/notifications.
/// [payload] has the same fields as the live message of the same [type].
@freezed
class AppNotification with _$AppNotification {
  const factory AppNotification({
    required String id,
    // ignore: invalid_annotation_target
    @JsonKey(unknownEnumValue: NotificationType.unknown)
    required NotificationType type,
    @Default(<String, dynamic>{}) Map<String, dynamic> payload,

    /// The friendship or lobby this is about.
    String? refId,
    required DateTime createdAt,
    DateTime? readAt,
  }) = _AppNotification;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      _$AppNotificationFromJson(json);
}

@freezed
class NotificationPage with _$NotificationPage {
  const factory NotificationPage({
    required List<AppNotification> items,
    @Default(false) bool hasMore,
  }) = _NotificationPage;

  factory NotificationPage.fromJson(Map<String, dynamic> json) =>
      _$NotificationPageFromJson(json);
}
