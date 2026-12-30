import '../../../core/models/card.dart';
import '../../../shared/utils/score_calculator.dart';

int countOf(Iterable<PlayingCard> cards) =>
    cards.fold(0, (sum, c) => sum + c.rank.peggingValue);

/// True when the cards are three or more consecutive ranks.
bool isRun(Iterable<PlayingCard> cards) {
  final ranks = cards.map((c) => c.rank.index).toList()..sort();
  if (ranks.length < 3) return false;
  for (var i = 1; i < ranks.length; i++) {
    if (ranks[i] != ranks[i - 1] + 1) return false;
  }
  return true;
}

/// What a card scores as it lands on the pegging pile.
class PegScore {
  final int points;

  /// "15 for 2 and a pair for 2". Empty when nothing scored.
  final String reason;

  const PegScore(this.points, this.reason);
}

/// Scores the newest card of [pile], the cards of the current count in order.
/// [handOver] is true when neither player has a card left after it. Mirrors
/// `score_pegging_play` in the engine.
PegScore scorePegging(List<PlayingCard> pile, {bool handOver = false}) {
  final parts = <String>[];
  var points = 0;
  void add(int value, String label) {
    points += value;
    parts.add('$label for $value');
  }

  final count = countOf(pile);
  if (count == 15 || count == 31) add(2, '$count');

  final same = pile.reversed.takeWhile((c) => c.rank == pile.last.rank).length;
  if (same == 2) add(2, 'a pair');
  if (same == 3) add(6, 'three of a kind');
  if (same == 4) add(12, 'four of a kind');

  for (var length = pile.length; length >= 3; length--) {
    if (isRun(pile.sublist(pile.length - length))) {
      add(length, 'a run of ${numberWord(length)}');
      break;
    }
  }
  if (handOver && count != 31) add(1, 'the last card');
  return PegScore(points, parts.join(' and '));
}

/// Points four kept cards hold before the cut.
int pointsInKeep(List<PlayingCard> keep) =>
    calculateDetailedBreakdown(keep.sublist(1), keep.first).combinations
        // Nobs needs a real cut, so the stand-in one can't earn it.
        .where((c) => c.type != 'nobs')
        .fold(0, (sum, c) => sum + c.points);

String numberWord(int n) =>
    const {3: 'three', 4: 'four', 5: 'five', 6: 'six', 7: 'seven'}[n] ?? '$n';

String pointsLabel(int n) => n == 1 ? '1 point' : '$n points';

/// "7" or "queen", as a card is named in a sentence.
String rankName(Rank rank) => switch (rank) {
  Rank.ace => 'ace',
  Rank.jack => 'jack',
  Rank.queen => 'queen',
  Rank.king => 'king',
  _ => rank.display,
};
