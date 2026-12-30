import 'package:cribbage_club/core/models/card.dart';
import 'package:cribbage_club/core/models/game_history_event.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/core/models/player.dart';
import 'package:cribbage_club/features/game/animation/animation_event.dart';
import 'package:cribbage_club/features/game/animation/game_animation_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// The score popup's event after [event] gives p1 [points].
ScoreChangedEvent _scoreFor(GameHistoryEvent event, int points) {
  final controller = GameAnimationController();
  addTearDown(controller.dispose);
  GameState state(int score, List<GameHistoryEvent> history) => GameState(
    gameId: 'g',
    stage: GameStage.pegging,
    players: [
      Player(id: 'p1', name: 'P1', score: score),
      const Player(id: 'p2', name: 'P2'),
    ],
    history: history,
  );
  const start = GameHistoryEvent.roundStarted(roundNumber: 1);
  controller.processStateUpdate(state(0, [start]));
  controller.processStateUpdate(state(points, [start, event]));
  return controller.events.whereType<ScoreChangedEvent>().single;
}

void main() {
  const four = PlayingCard(rank: Rank.four, suit: Suit.clubs);

  test('a last card and a Go are named apart', () {
    final lastCard = _scoreFor(
      const GameHistoryEvent.cardPlayed(
        playerId: 'p1',
        card: four,
        newCount: 15,
        pointsScored: 3,
        scoringReason: 'Fifteen, last card',
      ),
      3,
    );
    expect(lastCard.points, 3);
    expect(lastCard.reason, 'Fifteen, last card');

    final go = _scoreFor(
      const GameHistoryEvent.goAnnounced(playerId: 'p1', pointsScored: 1),
      1,
    );
    expect(go.reason, 'Go');
  });

  test('a cut jack is His Heels, for the dealer', () {
    final heels = _scoreFor(
      const GameHistoryEvent.deckCut(
        cutCard: PlayingCard(rank: Rank.jack, suit: Suit.clubs),
        cuttingPlayerId: 'p2',
        dealerScoredNobs: true,
      ),
      2,
    );
    expect(heels.playerId, 'p1');
    expect(heels.reason, 'His Heels');
  });
}
