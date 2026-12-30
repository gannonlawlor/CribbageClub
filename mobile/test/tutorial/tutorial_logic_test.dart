import 'package:cribbage_club/config/constants.dart';
import 'package:cribbage_club/core/models/card.dart';
import 'package:cribbage_club/core/services/settings_service.dart';
import 'package:cribbage_club/features/tutorial/data/pegging_drill.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_deck.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_lessons.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_scoring.dart';
import 'package:cribbage_club/features/tutorial/state/tutorial_progress_provider.dart';
import 'package:cribbage_club/features/tutorial/widgets/discard_exercise.dart';
import 'package:cribbage_club/shared/utils/score_calculator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

PlayingCard _c(Rank rank, [Suit suit = Suit.clubs]) =>
    PlayingCard(rank: rank, suit: suit);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('scripted deck', () {
    test('is 52 unique cards with the taught hand and cut in place', () {
      expect(tutorialDeck, hasLength(52));
      expect(tutorialDeck.toSet(), hasLength(52));
      expect(tutorialDeck.sublist(6, 10), tutorialKeep);
      expect(tutorialDeck.sublist(10, 12).map((c) => c.rank), [
        Rank.queen,
        Rank.king,
      ]);
      expect(tutorialDeck[32], _c(Rank.four, Suit.diamonds));
    });

    test('the suggested keep counts 9 with the cut', () {
      final score = calculateDetailedBreakdown(tutorialKeep, tutorialDeck[32]);
      expect(score.totalScore, 9);
      expect(score.combinations.where((c) => c.type == 'fifteen').length, 2);
      expect(score.combinations.singleWhere((c) => c.type == 'run').points, 5);
    });
  });

  group('validators', () {
    test('isRun needs three or more consecutive ranks, in any order', () {
      expect(isRun([_c(Rank.nine), _c(Rank.jack), _c(Rank.ten)]), isTrue);
      expect(isRun([_c(Rank.nine), _c(Rank.ten)]), isFalse);
      expect(isRun([_c(Rank.nine), _c(Rank.nine), _c(Rank.ten)]), isFalse);
      expect(isRun([_c(Rank.queen), _c(Rank.king), _c(Rank.ace)]), isFalse);
    });

    test('scorePegging scores the last card laid', () {
      int points(List<Rank> pile) =>
          scorePegging([for (final r in pile) _c(r)]).points;
      expect(points([Rank.eight]), 0);
      expect(points([Rank.eight, Rank.seven]), 2);
      expect(points([Rank.seven, Rank.seven]), 2);
      expect(points([Rank.five, Rank.five, Rank.five]), 8); // 15 and trips
      expect(points([Rank.two, Rank.two, Rank.two, Rank.two]), 12);
      expect(points([Rank.four, Rank.six, Rank.five]), 5); // 15 and a run
      expect(points([Rank.king, Rank.queen, Rank.ace, Rank.king]), 2); // 31
    });

    test('the run row hides exactly one run of four', () {
      final runs = calculateDetailedBreakdown(
        runCards.sublist(1),
        runCards.first,
      ).combinations.where((c) => c.type == 'run');
      expect(runs.single.points, 4);
    });

    test('the best throw keeps 9 and every other keeps less', () {
      for (var i = 0; i < discardHand.length; i++) {
        for (var j = i + 1; j < discardHand.length; j++) {
          final thrown = {discardHand[i], discardHand[j]};
          final keep = discardHand.where((c) => !thrown.contains(c)).toList();
          final feedback = discardFeedback(thrown);
          if (thrown.containsAll(bestDiscard)) {
            expect(pointsInKeep(keep), 9);
            expect(feedback, contains('three fifteens and a run of three'));
          } else {
            expect(pointsInKeep(keep), lessThan(9));
            expect(feedback, contains('Another throw keeps 9'));
          }
        }
      }
    });

    test('counting answers match the score calculator', () {
      final score = calculateDetailedBreakdown(countingHand, countingCut);
      for (final step in countingSteps) {
        final points = score.combinations
            .where((c) => c.type == step.type)
            .fold(0, (sum, c) => sum + c.points);
        expect(step.answer, points, reason: step.type);
        expect(step.options, contains(points));
      }
      expect(score.totalScore, 13);
    });
  });

  group('PeggingDrill', () {
    PlayingCard held(PeggingDrill d, Rank rank) =>
        d.hand.firstWhere((c) => c.rank == rank);

    test('waits for the card that makes 15', () {
      final drill = PeggingDrill();
      drill.play(held(drill, Rank.nine));
      expect(drill.count, 8);
      expect(drill.hand, hasLength(4));
      expect(drill.message, contains('makes 17 and scores nothing'));
    });

    for (final (order, opponent) in [
      ([Rank.five, Rank.six], 5),
      ([Rank.six, Rank.five], 2),
    ]) {
      test('plays out with the ${order.first.display} first', () {
        final drill = PeggingDrill();
        drill.play(held(drill, Rank.seven));
        expect(drill.message, contains('You score 15 for 2'));
        expect(drill.count, 22);
        drill.play(held(drill, Rank.nine));
        expect(drill.message, contains('You score 31 for 2'));
        expect(drill.count, 4);
        drill.play(held(drill, order.first));
        drill.play(held(drill, order.last));
        expect(drill.isDone, isTrue);
        expect(drill.count, 18);
        expect(drill.learnerPoints, 8);
        expect(drill.opponentPoints, opponent);
      });
    }
  });

  test('no copy uses an exclamation point', () {
    for (final lesson in tutorialLessons) {
      expect('${lesson.title}${lesson.body.join()}', isNot(contains('!')));
    }
  });

  group('persistence', () {
    Future<TutorialProgressNotifier> load() async {
      final notifier = TutorialProgressNotifier();
      await pumpEventQueue();
      return notifier;
    }

    test('progress survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await load();
      expect(first.state.step, 0);
      expect(first.state.completed, isFalse);
      await first.setStep(3);

      final second = await load();
      expect(second.state.step, 3);
      await second.markCompleted();

      final third = await load();
      expect(third.state.step, 0);
      expect(third.state.completed, isTrue);
    });

    test('an out-of-range saved step is clamped', () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.tutorialStepKey: 99,
      });
      expect((await load()).state.step, tutorialLessons.length - 1);
    });

    test('the tile shows by default and removal persists', () async {
      SharedPreferences.setMockInitialValues({});
      expect((await SettingsService().loadAll()).showLearnTile, isTrue);
      await SettingsService().setShowLearnTile(false);
      expect((await SettingsService().loadAll()).showLearnTile, isFalse);
    });
  });
}
