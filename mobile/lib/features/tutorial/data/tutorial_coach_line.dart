import '../../../core/models/card.dart';
import '../../../core/models/game_history_event.dart';
import '../../../core/models/game_state.dart';
import 'tutorial_deck.dart';
import 'tutorial_scoring.dart';

/// True once every score of the guided hand has been counted.
bool guidedHandFinished(GameState gs) =>
    gs.history.any((e) => e is CribCounted);

/// What the coach says about the table as it stands for [playerId]. Reads only
/// the state, so it is right whichever steps the auto-play settings took.
/// Names particular cards only when the player really holds them.
String tutorialCoachLine(GameState gs, String playerId) {
  final me = gs.players.firstWhere((p) => p.id == playerId);
  final isDealer = gs.players[gs.dealerIndex].id == playerId;
  final myTurn = gs.currentPlayerId == playerId;
  final round = _currentRound(gs);

  switch (gs.stage) {
    case GameStage.dealing:
      return 'Six cards each.';

    case GameStage.discardingToCrib:
      if (me.hand.length <= 4) {
        return 'Your opponent is choosing two cards for the crib.';
      }
      final crib = gs.history.whereType<CribCounted>().lastOrNull;
      if (crib == null) {
        return _holdsScriptedKeep(me.hand)
            ? 'Keep the 5-6-7-8. Throw the queen and king to the crib, which '
                  'belongs to your opponent this hand.'
            : 'Throw two cards to the crib, which belongs to your opponent '
                  'this hand.';
      }
      final advice = isDealer
          ? 'You deal now, so the crib is yours. Throw cards that score '
                'together.'
          : 'The crib is your opponent\'s. Avoid throwing a 5 or a pair.';
      return 'The last crib scored ${crib.totalPoints}. $advice';

    case GameStage.cutting:
      return myTurn
          ? 'You cut, because your opponent dealt. The card turned up joins '
                'every hand.'
          : 'Your opponent cuts. The card turned up joins every hand.';

    case GameStage.pegging:
      return _peggingLine(gs, playerId, me.hand, myTurn, round);

    case GameStage.counting:
      final counts = round.whereType<HandCounted>().toList();
      final last = counts.lastOrNull;
      if (last == null) {
        if (!myTurn) return 'Your opponent did not deal, so they count first.';
        return _holdsScriptedKeep(gs.handsForCounting[playerId] ?? const []) &&
                gs.cutCard?.rank == Rank.four
            ? 'You count first. Look for the run of five and two fifteens.'
            : 'You count first. Look for fifteens, pairs and runs, with the '
                  'cut.';
      }
      final counted = last.playerId == playerId
          ? 'Your hand scored ${last.totalPoints}.'
          : 'Your opponent\'s hand scored ${last.totalPoints}.';
      final next = counts.length == 1
          ? (isDealer ? 'Now count yours.' : 'Your opponent counts next.')
          : (isDealer ? 'Now count your crib.' : 'Their crib is counted last.');
      return '$counted $next';

    case GameStage.gameOver:
      return '';
  }
}

String _peggingLine(
  GameState gs,
  String playerId,
  List<PlayingCard> hand,
  bool myTurn,
  List<GameHistoryEvent> round,
) {
  final plays = round.whereType<CardPlayed>();
  if (plays.isEmpty) {
    final cut = gs.cutCard;
    final heels = round.any((e) => e is DeckCut && e.dealerScoredNobs)
        ? ' A jack scores 2 for the dealer.'
        : '';
    final lead = myTurn
        ? 'You lead, so play any card.'
        : 'Your opponent leads.';
    return cut == null
        ? lead
        : 'The cut is the ${cut.rank.display}${cut.suit.symbol}.$heels $lead';
  }
  if (gs.players.every((p) => p.hand.isEmpty)) {
    final last = plays.last;
    final down = last.newCount == 31
        ? 'The last card made 31, for 2.'
        : last.playerId == playerId
        ? 'You laid the last card, for 1.'
        : 'Your opponent laid the last card, for 1.';
    return '$down The hands are counted next.';
  }

  final count = gs.peggingCount;
  if (count == 31) return '31 for 2. The count starts again at zero.';
  if (!myTurn) return 'The count is $count. Your opponent is playing.';
  if (hand.isEmpty) return 'You have no cards left, so you say Go.';
  final isLastCard = gs.players.fold(0, (n, p) => n + p.hand.length) == 1;
  if (count == 0) {
    return isLastCard
        ? 'The count starts again. Yours is the last card of the hand, for 1.'
        : 'The count starts again. You lead.';
  }

  final playable = hand.where((c) => c.rank.peggingValue + count <= 31);
  if (playable.isEmpty) {
    return 'The count is $count and none of your cards fit under 31, so you '
        'say Go.';
  }

  PlayingCard? best;
  var bestScore = const PegScore(0, '');
  for (final card in playable) {
    final score = scorePegging([...gs.playedCards, card], handOver: isLastCard);
    if (score.points > bestScore.points) {
      best = card;
      bestScore = score;
    }
  }
  if (best != null) {
    return 'The count is $count. Your ${rankName(best.rank)} scores '
        '${bestScore.reason}.';
  }
  return playable.length == hand.length
      ? 'The count is $count. Nothing scores here, so play any card.'
      : 'The count is $count. Play a card worth ${31 - count} or less.';
}

bool _holdsScriptedKeep(List<PlayingCard> cards) =>
    tutorialKeep.every(cards.contains);

/// Everything since the last deal.
List<GameHistoryEvent> _currentRound(GameState gs) =>
    gs.history.sublist(gs.history.lastIndexWhere((e) => e is RoundStarted) + 1);
