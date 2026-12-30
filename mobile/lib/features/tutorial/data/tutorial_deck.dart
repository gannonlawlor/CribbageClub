import '../../../core/models/card.dart';

/// Marks a guided-hand game. Keeps the `local_` prefix, so everything that
/// handles local games handles these too.
const tutorialGamePrefix = 'local_tutorial_';

bool isTutorialGame(String gameId) => gameId.startsWith(tutorialGamePrefix);

/// The four cards the coach suggests keeping. With the 4♦ cut they make a run
/// of five and two fifteens, for 9.
const tutorialKeep = [
  PlayingCard(rank: Rank.five, suit: Suit.hearts),
  PlayingCard(rank: Rank.six, suit: Suit.spades),
  PlayingCard(rank: Rank.seven, suit: Suit.diamonds),
  PlayingCard(rank: Rank.eight, suit: Suit.clubs),
];

const _learnerHand = [
  ...tutorialKeep,
  PlayingCard(rank: Rank.queen, suit: Suit.hearts),
  PlayingCard(rank: Rank.king, suit: Suit.diamonds),
];

/// The easy bot throws the ace and eight, keeping a run of three.
const _botHand = [
  PlayingCard(rank: Rank.ace, suit: Suit.spades),
  PlayingCard(rank: Rank.eight, suit: Suit.diamonds),
  PlayingCard(rank: Rank.nine, suit: Suit.hearts),
  PlayingCard(rank: Rank.ten, suit: Suit.clubs),
  PlayingCard(rank: Rank.jack, suit: Suit.spades),
  PlayingCard(rank: Rank.king, suit: Suit.clubs),
];

const _cutCard = PlayingCard(rank: Rank.four, suit: Suit.diamonds);

/// The scripted 52-card order. The engine deals the first six to player 1
/// (the bot, who deals), the next six to player 2, and cuts index 32.
/// `engine/tests/tutorial_tests.rs` builds the same order.
final List<PlayingCard> tutorialDeck = _buildDeck();

List<PlayingCard> _buildDeck() {
  final dealt = [..._botHand, ..._learnerHand];
  final rest = [
    for (final suit in Suit.values)
      for (final rank in Rank.values) PlayingCard(rank: rank, suit: suit),
  ].where((c) => !dealt.contains(c) && c != _cutCard).toList();
  return List.unmodifiable([...dealt, ...rest..insert(20, _cutCard)]);
}
