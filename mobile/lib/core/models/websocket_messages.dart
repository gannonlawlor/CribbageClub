import 'package:freezed_annotation/freezed_annotation.dart';
import 'game_state.dart';

part 'websocket_messages.freezed.dart';
part 'websocket_messages.g.dart';

@freezed
class GameStateUpdateMessage with _$GameStateUpdateMessage {
  const factory GameStateUpdateMessage({
    required String gameId,
    required GameState gameState,
    String? turnStartedAt,
    @Default(30000) int turnTimeLimitMs,
    @Default(120000) int player1TimeBankMs,
    @Default(120000) int player2TimeBankMs,
    @Default(false) bool isTimed,
    int? timestamp,

    /// Which filtered view [gameState] is: "PLAYER" (our own view, from the
    /// user queue) or "SPECTATOR" (all hands hidden, from the game topic).
    /// Null on servers that predate the field.
    String? view,
  }) = _GameStateUpdateMessage;

  factory GameStateUpdateMessage.fromJson(Map<String, dynamic> json) =>
      _$GameStateUpdateMessageFromJson(json);
}

@freezed
class GameErrorMessage with _$GameErrorMessage {
  const factory GameErrorMessage({
    required String gameId,
    required String error,
    int? timestamp,
  }) = _GameErrorMessage;

  factory GameErrorMessage.fromJson(Map<String, dynamic> json) =>
      _$GameErrorMessageFromJson(json);
}

/// GAME_FOUND from the user notification queue, and the data payload of the
/// matching push: a lobby this player was waiting in became a game.
@freezed
class GameFoundMessage with _$GameFoundMessage {
  const factory GameFoundMessage({
    required String gameId,
    String? opponentName,

    /// Lobby the game started from. Null on servers that predate the field.
    String? lobbyId,
    int? timestamp,
  }) = _GameFoundMessage;

  factory GameFoundMessage.fromJson(Map<String, dynamic> json) =>
      _$GameFoundMessageFromJson(json);
}
