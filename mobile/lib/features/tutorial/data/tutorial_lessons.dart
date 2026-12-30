import '../../../core/models/card.dart';

/// What sits under a lesson's copy.
enum LessonVisual {
  board,
  fifteens,
  runs,
  discard,
  cut,
  pegging,
  counting,
  guidedHand,
}

class TutorialLesson {
  final String title;
  final List<String> body;
  final LessonVisual visual;

  /// Whether Continue waits for an exercise. Skip passes it either way.
  final bool hasExercise;

  const TutorialLesson({
    required this.title,
    required this.body,
    required this.visual,
    this.hasExercise = false,
  });
}

const tutorialLessons = [
  TutorialLesson(
    title: 'The race to 121',
    body: [
      'Two players race their pegs around the board. The first to reach 121 '
          'points wins, even in the middle of a hand.',
      'Points come from three places: pegging as cards are played, counting '
          'your hand, and counting the crib.',
    ],
    visual: LessonVisual.board,
  ),
  TutorialLesson(
    title: 'Card values and fifteens',
    body: [
      'An ace is 1. Number cards are worth their number. Tens, jacks, queens '
          'and kings are all worth 10.',
      'Any cards that add up to 15 score 2 points. Tap cards that total 15.',
    ],
    visual: LessonVisual.fifteens,
    hasExercise: true,
  ),
  TutorialLesson(
    title: 'Pairs and runs',
    body: [
      'Two cards of the same rank are a pair, for 2 points. Three of a kind '
          'is 6 and four of a kind is 12.',
      'Three or more ranks in a row are a run, for 1 point per card. Suits '
          'do not matter, and the ace is always low. Tap the longest run.',
    ],
    visual: LessonVisual.runs,
    hasExercise: true,
  ),
  TutorialLesson(
    title: 'The deal and the crib',
    body: [
      'Each player is dealt six cards and throws two into the crib, an extra '
          'hand that belongs to the dealer.',
      'Keep cards that score together. When the crib is your opponent\'s, '
          'avoid throwing a 5 or a pair into it. Your opponent dealt this '
          'one: pick two to throw.',
    ],
    visual: LessonVisual.discard,
    hasExercise: true,
  ),
  TutorialLesson(
    title: 'The cut and His Heels',
    body: [
      'After the throw, the player who did not deal cuts the deck and one '
          'card is turned up. It counts as a fifth card in both hands and in '
          'the crib.',
      'If the cut card is a jack, the dealer scores 2 at once. That is '
          'called His Heels.',
    ],
    visual: LessonVisual.cut,
  ),
  TutorialLesson(
    title: 'Pegging to 31',
    body: [
      'Players take turns laying a card and adding to a running count, which '
          'cannot pass 31. Making 15 or 31 scores 2. Pairs and runs score '
          'when the cards land one after another.',
      'If none of your cards fit, you say Go and your opponent plays on '
          'while they can. When neither of you can play, whoever laid the '
          'last card scores 1 and the count starts again.',
      'The last card of the hand also scores 1. If it makes 31, it scores '
          'the 2 for 31 and nothing more.',
    ],
    visual: LessonVisual.pegging,
    hasExercise: true,
  ),
  TutorialLesson(
    title: 'Counting the hand',
    body: [
      'After pegging, count your four cards together with the cut. A card can '
          'be used in more than one combination.',
      'Four cards of one suit in your hand are a flush for 4, or 5 if the cut '
          'matches. A jack in your hand that matches the suit of the cut is '
          'His Nobs, for 1.',
    ],
    visual: LessonVisual.counting,
    hasExercise: true,
  ),
  TutorialLesson(
    title: 'The crib, then a real hand',
    body: [
      'The player who did not deal counts first. Then the dealer counts '
          'their hand and the crib. In the crib, a flush needs all five cards. The deal '
          'changes sides every hand, until someone reaches 121.',
      'Next is a hand against the easy bot, with a short note at each step.',
    ],
    visual: LessonVisual.guidedHand,
  ),
];

const fifteenCards = [
  PlayingCard(rank: Rank.five, suit: Suit.hearts),
  PlayingCard(rank: Rank.king, suit: Suit.spades),
  PlayingCard(rank: Rank.seven, suit: Suit.diamonds),
  PlayingCard(rank: Rank.eight, suit: Suit.clubs),
  PlayingCard(rank: Rank.two, suit: Suit.spades),
];

/// Hides 9-10-J-Q.
const runCards = [
  PlayingCard(rank: Rank.jack, suit: Suit.spades),
  PlayingCard(rank: Rank.four, suit: Suit.diamonds),
  PlayingCard(rank: Rank.nine, suit: Suit.clubs),
  PlayingCard(rank: Rank.queen, suit: Suit.hearts),
  PlayingCard(rank: Rank.two, suit: Suit.spades),
  PlayingCard(rank: Rank.ten, suit: Suit.diamonds),
];

const discardHand = [
  PlayingCard(rank: Rank.two, suit: Suit.diamonds),
  PlayingCard(rank: Rank.five, suit: Suit.spades),
  PlayingCard(rank: Rank.eight, suit: Suit.spades),
  PlayingCard(rank: Rank.ten, suit: Suit.diamonds),
  PlayingCard(rank: Rank.jack, suit: Suit.clubs),
  PlayingCard(rank: Rank.queen, suit: Suit.hearts),
];

const bestDiscard = [
  PlayingCard(rank: Rank.two, suit: Suit.diamonds),
  PlayingCard(rank: Rank.eight, suit: Suit.spades),
];

const heelsCard = PlayingCard(rank: Rank.jack, suit: Suit.diamonds);

const peggingOpponentCards = [
  PlayingCard(rank: Rank.eight, suit: Suit.diamonds),
  PlayingCard(rank: Rank.seven, suit: Suit.hearts),
  PlayingCard(rank: Rank.four, suit: Suit.spades),
  PlayingCard(rank: Rank.three, suit: Suit.diamonds),
];

const peggingLearnerCards = [
  PlayingCard(rank: Rank.five, suit: Suit.diamonds),
  PlayingCard(rank: Rank.six, suit: Suit.hearts),
  PlayingCard(rank: Rank.seven, suit: Suit.spades),
  PlayingCard(rank: Rank.nine, suit: Suit.clubs),
];

const countingHand = [
  PlayingCard(rank: Rank.seven, suit: Suit.diamonds),
  PlayingCard(rank: Rank.eight, suit: Suit.spades),
  PlayingCard(rank: Rank.nine, suit: Suit.clubs),
  PlayingCard(rank: Rank.jack, suit: Suit.hearts),
];

const countingCut = PlayingCard(rank: Rank.eight, suit: Suit.hearts);

class CountingStep {
  /// Matches `ScoringCombination.type`, so tests can check the answer.
  final String type;
  final String question;
  final List<int> options;
  final int answer;
  final String explanation;

  const CountingStep({
    required this.type,
    required this.question,
    required this.options,
    required this.answer,
    required this.explanation,
  });
}

const countingSteps = [
  CountingStep(
    type: 'fifteen',
    question: 'How many points in fifteens?',
    options: [0, 2, 4, 6],
    answer: 4,
    explanation: 'The 7 makes 15 with each 8, so two fifteens for 4.',
  ),
  CountingStep(
    type: 'pair',
    question: 'How many in pairs?',
    options: [0, 2, 4, 6],
    answer: 2,
    explanation: 'The two 8s are a pair for 2.',
  ),
  CountingStep(
    type: 'run',
    question: 'How many in runs?',
    options: [0, 3, 4, 6],
    answer: 6,
    explanation: '7-8-9 is a run of three, once with each 8, for 6.',
  ),
  CountingStep(
    type: 'flush',
    question: 'How many for a flush?',
    options: [0, 4, 5],
    answer: 0,
    explanation: 'The suits are mixed, so there is no flush.',
  ),
  CountingStep(
    type: 'nobs',
    question: 'How many for His Nobs?',
    options: [0, 1],
    answer: 1,
    explanation: 'Your jack is a heart and so is the cut, for 1.',
  ),
];
