import 'package:cribbage_club/app.dart';
import 'package:cribbage_club/config/constants.dart';
import 'package:cribbage_club/core/engine/local_game_service.dart';
import 'package:cribbage_club/core/models/card.dart';
import 'package:cribbage_club/core/models/game_action.dart';
import 'package:cribbage_club/core/models/game_history_event.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/core/services/local_game_history_service.dart';
import 'package:cribbage_club/core/services/settings_provider.dart';
import 'package:cribbage_club/features/game/animation/game_animation_controller.dart';
import 'package:cribbage_club/features/game/state/game_providers.dart';
import 'package:cribbage_club/features/game/widgets/cut_for_deal_overlay.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_coach_line.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_deck.dart';
import 'package:cribbage_club/features/tutorial/widgets/tutorial_coach.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'engine_library.dart';

GameState _start(LocalGameService service) => service.createScriptedGame(
  humanPlayerId: 'me',
  humanPlayerName: 'Player',
  deck: tutorialDeck,
);

PlayingCard? _playable(GameState gs) => gs.players
    .firstWhere((p) => p.id == 'me')
    .hand
    .where((c) => c.rank.peggingValue + gs.peggingCount <= 31)
    .firstOrNull;

/// The action a learner following the coach would take.
GameAction _nextAction(GameState gs) => switch (gs.stage) {
  GameStage.discardingToCrib => GameAction.discardToCrib(
    playerId: 'me',
    card: gs.players.firstWhere((p) => p.id == 'me').hand.last,
  ),
  GameStage.cutting => const GameAction.cutDeck(playerId: 'me'),
  GameStage.pegging => switch (_playable(gs)) {
    final card? => GameAction.playCard(playerId: 'me', card: card),
    null => const GameAction.go(playerId: 'me'),
  },
  _ => const GameAction.countHand(playerId: 'me'),
};

/// Taps through the lessons' last page to the table.
Future<ProviderContainer> _openGuidedHand(
  WidgetTester tester, {
  SettingsState settings = const SettingsState(animationSpeed: 4),
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({AppConstants.tutorialStepKey: 7});
  setInitialSettings(settings);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // The notifier disposes this controller as well, so the provider's own
        // dispose trips an assertion when the test tears its container down.
        gameAnimationProvider.overrideWith(
          (ref, gameId) => GameAnimationController(),
        ),
      ],
      child: const App(),
    ),
  );
  await tester.pumpAndSettle();
  final tile = find.text('A short playable introduction');
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Play a guided hand'));
  await _run(tester, 2);
  // The opening cut-for-deal: pick a card, then dismiss the result.
  await tester.tapAt(Offset(size.width / 2, size.height / 2));
  await _run(tester, 4);
  if (find.byType(CutForDealOverlay).evaluate().isNotEmpty) {
    await tester.tapAt(Offset(size.width / 2, size.height / 2));
  }
  await _run(tester, 2);
  expect(find.byType(CutForDealOverlay), findsNothing);
  return ProviderScope.containerOf(
    tester.element(find.byType(TutorialCoachStrip)),
  );
}

/// The table has timers and looping animations, so it never settles.
Future<void> _run(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadHostEngine);

  group('guided hand', () {
    test('createScriptedGame deals the script and cuts the 4♦', () {
      final service = LocalGameService();
      final start = _start(service);
      expect(isTutorialGame(start.gameId), isTrue);
      expect(isLocalGame(start.gameId), isTrue);
      expect(start.dealerIndex, 0);
      expect(start.players[0].id, startsWith('ai_'));
      expect(start.currentPlayerId, 'me');
      final dealt = start.history.whereType<CardsDealt>().single.dealtHands;
      expect(dealt['me'], tutorialDeck.sublist(6, 12));
      expect(dealt[start.players[0].id], tutorialDeck.sublist(0, 6));

      var gs = start;
      while (gs.cutCard == null) {
        gs = service.applyHumanAction(_nextAction(gs));
      }
      expect(gs.cutCard, tutorialDeck[32]);
    });

    test('the coach follows the hand and its advice is worth 9', () {
      final service = LocalGameService();
      var gs = _start(service);
      final lines = <GameStage, List<String>>{};
      while (!guidedHandFinished(gs)) {
        lines.putIfAbsent(gs.stage, () => []).add(tutorialCoachLine(gs, 'me'));
        gs = service.applyActionOnly(_nextAction(gs));
        while (gs.currentPlayerId != 'me' && !guidedHandFinished(gs)) {
          lines
              .putIfAbsent(gs.stage, () => [])
              .add(tutorialCoachLine(gs, 'me'));
          gs = service.processAIStep();
        }
      }
      expect(
        lines[GameStage.discardingToCrib]!.first,
        contains('Keep the 5-6-7-8. Throw the queen and king'),
      );
      expect(lines[GameStage.cutting]!.single, contains('You cut'));
      expect(
        lines[GameStage.pegging]!.first,
        'The cut is the 4♦. You lead, so play any card.',
      );
      expect(lines[GameStage.counting], [
        'You count first. Look for the run of five and two fifteens.',
        'Your hand scored 9. Your opponent counts next.',
        "Your opponent's hand scored 3. Their crib is counted last.",
      ]);
      expect(
        tutorialCoachLine(gs, 'me'),
        allOf(contains('The last crib scored 4.'), contains('You deal now')),
      );
    });

    test('the coach always has something to say through to 121', () {
      final service = LocalGameService();
      var gs = _start(service);
      while (gs.stage != GameStage.gameOver) {
        expect(tutorialCoachLine(gs, 'me'), isNotEmpty);
        if (gs.currentPlayerId != 'me') {
          gs = service.processAIStep();
          continue;
        }
        final cribIsNext =
            gs.stage == GameStage.counting &&
            gs.players[gs.dealerIndex].id == 'me' &&
            tutorialCoachLine(gs, 'me').contains('Now count your crib');
        gs = service.applyActionOnly(
          cribIsNext
              ? const GameAction.countCrib(playerId: 'me')
              : _nextAction(gs),
        );
      }
      expect(tutorialCoachLine(gs, 'me'), isEmpty);
    });

    for (final auto in [true, false]) {
      testWidgets('plays on the real table with auto-play $auto', (
        tester,
      ) async {
        final container = await _openGuidedHand(
          tester,
          settings: SettingsState(
            animationSpeed: 4,
            soundEnabled: false,
            hapticsEnabled: false,
            autoCut: auto,
            autoGo: auto,
          ),
        );
        final strip = find.byType(TutorialCoachStrip);
        final gameId = tester.widget<TutorialCoachStrip>(strip).gameId;
        GameState game() =>
            container.read(localGameNotifierProvider(gameId)).gameState!;
        expect(find.textContaining('Keep the 5-6-7-8'), findsOneWidget);

        final notifier = container.read(
          localGameNotifierProvider(gameId).notifier,
        );
        final hand = game().players[1].hand;
        notifier.discardCards(hand.sublist(4));
        await _run(tester, 2);
        if (!auto) {
          expect(find.textContaining('You cut'), findsOneWidget);
          await tester.tap(find.text('Cut Deck'));
          await _run(tester, 2);
        }
        expect(find.textContaining('The cut is the 4♦'), findsOneWidget);

        for (var i = 0; i < 40 && !guidedHandFinished(game()); i++) {
          final gs = game();
          if (gs.currentPlayerId == gs.players[1].id) {
            if (gs.stage == GameStage.counting) {
              await tester.tap(find.text('Auto count'));
            } else {
              final card = gs.players[1].hand
                  .where((c) => c.rank.peggingValue + gs.peggingCount <= 31)
                  .firstOrNull;
              if (card != null) {
                notifier.playCard(card);
              } else if (!auto) {
                await tester.tap(find.text('Go'));
              }
            }
          }
          await _run(tester, 1);
        }
        expect(guidedHandFinished(game()), isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(AppConstants.tutorialCompletedKey), isTrue);

        await _run(tester, 3);
        await tester.tap(find.text('Finish\ntutorial'));
        await _run(tester, 1);
        expect(find.text('Tutorial complete'), findsOneWidget);
        await tester.tap(find.text('Remove the Learn tile from home'));
        await _run(tester, 1);
        await tester.tap(find.text('Done'));
        await _run(tester, 2);

        // Home again, with no loss recorded and nothing to resume.
        expect(strip, findsNothing);
        expect(find.text('Learn cribbage'), findsNothing);
        final history = LocalGameHistoryService();
        expect(await history.getActiveGame(), isNull);
        expect(await history.getGameRecords(), isEmpty);
      });
    }

    testWidgets('ending early asks first and records nothing', (tester) async {
      await _openGuidedHand(tester);
      await tester.tap(find.text('End\ntutorial'));
      await _run(tester, 1);
      await tester.tap(find.text('Keep playing'));
      await _run(tester, 1);
      expect(find.byType(TutorialCoachStrip), findsOneWidget);

      await tester.tap(find.text('End\ntutorial'));
      await _run(tester, 1);
      await tester.tap(find.text('End'));
      await _run(tester, 2);
      expect(find.byType(TutorialCoachStrip), findsNothing);
      final history = LocalGameHistoryService();
      expect(await history.getActiveGame(), isNull);
      expect(await history.getGameRecords(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppConstants.tutorialCompletedKey), isNull);
    });

    testWidgets('reaching 121 shows the completion dialog', (tester) async {
      final container = await _openGuidedHand(tester);
      final gameId = tester
          .widget<TutorialCoachStrip>(find.byType(TutorialCoachStrip))
          .gameId;
      final notifier = container.read(
        localGameNotifierProvider(gameId).notifier,
      );
      final gs = container.read(localGameNotifierProvider(gameId)).gameState!;
      notifier.discardCards(gs.players[1].hand.sublist(4));
      await _run(tester, 3);
      notifier.devSetScore(gs.players[1].id, 120);
      for (var i = 0; i < 20; i++) {
        final now = container
            .read(localGameNotifierProvider(gameId))
            .gameState!;
        if (now.stage == GameStage.gameOver) break;
        if (now.currentPlayerId == now.players[1].id) {
          if (now.stage == GameStage.counting) {
            notifier.countHand();
          } else {
            final card = now.players[1].hand
                .where((c) => c.rank.peggingValue + now.peggingCount <= 31)
                .firstOrNull;
            if (card != null) notifier.playCard(card);
          }
        }
        await _run(tester, 1);
      }
      expect(find.text('Tutorial complete'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppConstants.tutorialCompletedKey), isTrue);
    });

    testWidgets('asks before replacing an unfinished bot game', (tester) async {
      final other = LocalGameService();
      final game = other.createGame(
        humanPlayerId: 'me',
        humanPlayerName: 'Player',
        difficulty: 'hard',
      );
      SharedPreferences.setMockInitialValues({});
      await LocalGameHistoryService().saveActiveGame(
        game,
        other.aiPlayerId!,
        'hard',
      );
      await (await SharedPreferences.getInstance()).setInt(
        AppConstants.tutorialStepKey,
        7,
      );
      setInitialSettings(const SettingsState());
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ProviderScope(child: App()));
      await tester.pumpAndSettle();
      final tile = find.text('A short playable introduction');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play a guided hand'));
      await tester.pumpAndSettle();
      expect(find.text('Replace your bot game?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      final active = await LocalGameHistoryService().getActiveGame();
      expect(active!.gameState.gameId, game.gameId);
    });
  }, skip: skipWithoutEngine);
}
