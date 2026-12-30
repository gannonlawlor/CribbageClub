import '../../../core/models/card.dart';
import 'tutorial_lessons.dart';
import 'tutorial_scoring.dart';

/// The scripted exchange behind the pegging lesson. The opponent's cards are
/// fixed. The first two plays have one scoring card each and wait for it, and
/// the last two can go in either order.
class PeggingDrill {
  final List<PlayingCard> hand = List.of(peggingLearnerCards);
  final List<PlayingCard> _opponent = List.of(peggingOpponentCards);

  /// The cards of the current count, oldest first.
  final List<PlayingCard> pile = [];
  int learnerPoints = 0;
  int opponentPoints = 0;
  late String message;

  PeggingDrill() {
    message =
        'Your opponent leads the ${_opponentPlays()}. '
        'Find the card that makes 15.';
  }

  int get count => countOf(pile);
  bool get isDone => hand.isEmpty;

  String _opponentPlays() {
    final card = _opponent.removeAt(0);
    pile.add(card);
    opponentPoints += scorePegging(pile).points;
    return rankName(card.rank);
  }

  void play(PlayingCard card) {
    if (!hand.contains(card)) return;
    final next = [...pile, card];
    final score = scorePegging(
      next,
      handOver: hand.length == 1 && _opponent.isEmpty,
    );

    final target = switch (hand.length) {
      4 => 15,
      3 => 31,
      _ => null,
    };
    if (target != null && countOf(next) != target) {
      message =
          'The ${rankName(card.rank)} makes ${countOf(next)} and scores '
          'nothing. Find the card that makes $target.';
      return;
    }

    hand.remove(card);
    pile.add(card);
    learnerPoints += score.points;
    final mine = score.points > 0
        ? 'You score ${score.reason}.'
        : 'The count is $count.';

    if (isDone) {
      message =
          '$mine You pegged $learnerPoints, your opponent $opponentPoints.';
      return;
    }

    if (count == 31) {
      pile.clear();
      message =
          '$mine The count starts again at zero, and your opponent leads the '
          '${_opponentPlays()}. Play either card.';
      return;
    }

    final played = _opponentPlays();
    final theirs = scorePegging(pile);
    message = [
      mine,
      'Your opponent plays the $played',
      if (theirs.points > 0) 'and scores ${theirs.reason}',
    ].join(' ');
    message += target == 15
        ? '. The count is $count. Find the card that makes 31.'
        : '. Your last card extends the run, and scores 1 more as the '
              'last card of the hand.';
  }
}
