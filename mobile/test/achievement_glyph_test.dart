import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cribbage_club/config/theme/theme_provider.dart';
import 'package:cribbage_club/core/models/achievement.dart';
import 'package:cribbage_club/features/profile/widgets/achievements_section.dart';
import 'package:cribbage_club/shared/widgets/achievement_glyph.dart';

const _catalogKeys = [
  'FIRST_GAME',
  'FIRST_WIN',
  'WINS_10',
  'WINS_50',
  'WINS_100',
  'STREAK_5',
  'STREAK_10',
  'BEAT_AI_MEDIUM',
  'BEAT_AI_HARD',
  'SKUNK',
  'DOUBLE_SKUNK',
  'SKUNK_AI_HARD',
  'COMEBACK',
  'HAND_20',
  'HAND_24',
  'HAND_29',
  'CRIB_12',
  'HIS_HEELS',
  'PEG_31',
  'PEG_12_ROUND',
  'FIRST_ONLINE_WIN',
  'RATING_1600',
  'FRIEND_ADDED',
  'PUZZLE_FIRST',
  'PUZZLE_OPTIMAL_10',
];

void main() {
  group('AchievementGlyph', () {
    test('maps every catalog key to lowercase asset path', () {
      for (final key in _catalogKeys) {
        expect(
          AchievementGlyph.assetPathForKey(key),
          'assets/achievements/${key.toLowerCase()}.png',
        );
      }
    });

    testWidgets(
      'AchievementsSection renders unlocked tiers and locked progress tiles',
      (tester) async {
        final response = AchievementsResponse(
          achievements: const [
            AchievementStatus(
              key: 'FIRST_GAME',
              name: 'Welcome to the Club',
              description: 'Finish a game',
              tier: AchievementTier.bronze,
              unlocked: true,
              sortOrder: 0,
            ),
            AchievementStatus(
              key: 'WINS_50',
              name: 'Club Veteran',
              description: 'Win 50 games',
              tier: AchievementTier.silver,
              target: 50,
              progress: 12,
              unlocked: false,
              sortOrder: 1,
            ),
            AchievementStatus(
              key: 'HAND_29',
              name: 'The Perfect Hand',
              description: 'Count the perfect 29 hand',
              tier: AchievementTier.gold,
              unlocked: true,
              sortOrder: 2,
            ),
          ],
          unlockedCount: 2,
          totalCount: 25,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildThemeData(AppThemeMode.classicDark),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: AchievementsSection(response: response),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACHIEVEMENTS'), findsOneWidget);
        expect(find.text('2/25'), findsOneWidget);
        expect(find.byType(AchievementGlyph), findsNWidgets(3));
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
      },
    );
  });
}
