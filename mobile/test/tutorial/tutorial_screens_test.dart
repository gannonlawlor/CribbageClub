import 'package:cribbage_club/app.dart';
import 'package:cribbage_club/config/constants.dart';
import 'package:cribbage_club/core/models/card.dart';
import 'package:cribbage_club/core/services/settings_provider.dart';
import 'package:cribbage_club/features/tutorial/data/tutorial_lessons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  setInitialSettings(const SettingsState());
  await tester.pumpWidget(const ProviderScope(child: App()));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _card(PlayingCard card) => find.byKey(ValueKey(card));

final _tile = find.text('A short playable introduction');
final _dismiss = find.byTooltip('Remove from home');

void main() {
  testWidgets('every lesson can be worked through in order', (tester) async {
    await _openApp(tester);
    await _tap(tester, _tile);
    expect(find.text('The race to 121'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    // Continue waits for the exercise.
    await _tap(tester, find.text('Continue'));
    expect(find.text('Card values and fifteens'), findsOneWidget);
    await _tap(tester, _card(fifteenCards[2]));
    await _tap(tester, _card(fifteenCards[3]));
    expect(find.text('7 + 8 = 15, for 2 points.'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    for (final i in [0, 2, 3, 5]) {
      await _tap(tester, _card(runCards[i]));
    }
    expect(find.textContaining('a run of four'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    for (final card in bestDiscard) {
      await _tap(tester, _card(card));
    }
    expect(find.textContaining('holds 9 points'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    expect(find.text('The cut and His Heels'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    for (final i in [2, 3, 0, 1]) {
      await _tap(tester, _card(peggingLearnerCards[i]));
    }
    expect(find.textContaining('You pegged 9'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    await _tap(tester, find.text('0'));
    expect(find.textContaining('Not 0.'), findsOneWidget);
    for (final step in countingSteps) {
      await _tap(tester, find.text('${step.answer}'));
    }
    expect(find.textContaining('The hand is worth 13.'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    expect(find.text('Play a guided hand'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(AppConstants.tutorialStepKey), 7);
  });

  testWidgets('Skip and Back move and the lesson is resumed', (tester) async {
    await _openApp(tester, prefs: {AppConstants.tutorialStepKey: 3});
    await _tap(tester, _tile);
    expect(find.text('The deal and the crib'), findsOneWidget);
    await _tap(tester, find.text('Skip'));
    expect(find.text('The cut and His Heels'), findsOneWidget);
    await _tap(tester, find.text('Back'));
    expect(find.text('The deal and the crib'), findsOneWidget);
    await _tap(tester, find.byIcon(Icons.arrow_back));
    await _tap(tester, _tile);
    expect(find.text('The deal and the crib'), findsOneWidget);
  });

  testWidgets('long-press removes the tile and Settings restores it', (
    tester,
  ) async {
    await _openApp(tester);
    expect(_dismiss, findsNothing);

    await tester.ensureVisible(_tile);
    await tester.longPress(_tile);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cancel'));
    expect(_tile, findsOneWidget);

    await tester.longPress(_tile);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Remove'));
    expect(_tile, findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppConstants.showLearnTileKey), isFalse);

    await _tap(tester, find.text('Settings'));
    final row = find.ancestor(
      of: find.text('Show on home screen'),
      matching: find.byType(Row),
    );
    await tester.scrollUntilVisible(find.text('Show on home screen'), 200);
    await _tap(
      tester,
      find.descendant(of: row.first, matching: find.byType(Switch)),
    );
    expect(prefs.getBool(AppConstants.showLearnTileKey), isTrue);
    await _tap(tester, find.text('Play'));
    expect(_tile, findsOneWidget);
  });

  testWidgets('the dismiss button appears once completed', (tester) async {
    await _openApp(tester, prefs: {AppConstants.tutorialCompletedKey: true});
    expect(find.text('Play it again anytime'), findsOneWidget);
    await _tap(tester, _dismiss);
    await _tap(tester, find.text('Remove'));
    expect(find.text('Learn cribbage'), findsNothing);
  });

  testWidgets('the Settings row opens the tutorial', (tester) async {
    await _openApp(tester);
    await _tap(tester, find.text('Settings'));
    await tester.scrollUntilVisible(find.text('Not completed'), 200);
    await _tap(tester, find.text('Not completed'));
    expect(find.text('The race to 121'), findsOneWidget);
  });
}
