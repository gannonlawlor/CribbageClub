// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$AppNotificationImpl _$$AppNotificationImplFromJson(
  Map<String, dynamic> json,
) => _$AppNotificationImpl(
  id: json['id'] as String,
  type: $enumDecode(
    _$NotificationTypeEnumMap,
    json['type'],
    unknownValue: NotificationType.unknown,
  ),
  payload:
      json['payload'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  refId: json['refId'] as String?,
  createdAt: DateTime.parse(json['createdAt'] as String),
  readAt: json['readAt'] == null
      ? null
      : DateTime.parse(json['readAt'] as String),
);

Map<String, dynamic> _$$AppNotificationImplToJson(
  _$AppNotificationImpl instance,
) => <String, dynamic>{
  'id': instance.id,
  'type': _$NotificationTypeEnumMap[instance.type]!,
  'payload': instance.payload,
  'refId': instance.refId,
  'createdAt': instance.createdAt.toIso8601String(),
  'readAt': instance.readAt?.toIso8601String(),
};

const _$NotificationTypeEnumMap = {
  NotificationType.friendRequest: 'FRIEND_REQUEST',
  NotificationType.friendAccepted: 'FRIEND_ACCEPTED',
  NotificationType.challengeReceived: 'CHALLENGE_RECEIVED',
  NotificationType.challengeDeclined: 'CHALLENGE_DECLINED',
  NotificationType.challengeCancelled: 'CHALLENGE_CANCELLED',
  NotificationType.gameFound: 'GAME_FOUND',
  NotificationType.achievementUnlocked: 'ACHIEVEMENT_UNLOCKED',
  NotificationType.unknown: 'unknown',
};

_$NotificationPageImpl _$$NotificationPageImplFromJson(
  Map<String, dynamic> json,
) => _$NotificationPageImpl(
  items: (json['items'] as List<dynamic>)
      .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
      .toList(),
  hasMore: json['hasMore'] as bool? ?? false,
);

Map<String, dynamic> _$$NotificationPageImplToJson(
  _$NotificationPageImpl instance,
) => <String, dynamic>{'items': instance.items, 'hasMore': instance.hasMore};
