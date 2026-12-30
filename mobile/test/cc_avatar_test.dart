import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cribbage_club/config/theme/theme_provider.dart';
import 'package:cribbage_club/shared/widgets/cc_screen.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: buildThemeData(AppThemeMode.classicDark),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('CcAvatar', () {
    testWidgets('maps and renders every avatarIndex from 0 through 15', (
      tester,
    ) async {
      for (var index = 0; index < CcAvatar.avatarCount; index++) {
        final expectedPath =
            'assets/avatars/avatar_${index.toString().padLeft(2, '0')}.png';
        expect(CcAvatar.assetPathForIndex(index), expectedPath);

        await tester.pumpWidget(
          _wrap(CcAvatar(name: 'Player $index', avatarIndex: index, size: 40)),
        );
        await tester.pump();

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget, reason: 'avatarIndex $index');
        final image = tester.widget<Image>(imageFinder);
        expect(
          image.image,
          isA<AssetImage>().having(
            (asset) => asset.assetName,
            'assetName',
            expectedPath,
          ),
          reason: 'avatarIndex $index',
        );

        // If the asset exists on disk, verify it is bundled and non-empty PNG.
        if (File(expectedPath).existsSync()) {
          final bytes = await rootBundle.load(expectedPath);
          expect(
            bytes.lengthInBytes,
            greaterThan(100),
            reason: 'bundled asset $expectedPath should be non-empty',
          );
        }
      }
    });

    testWidgets(
      'falls back to initial-letter mark for null and out-of-range indexes',
      (tester) async {
        for (final index in <int?>[null, -1, CcAvatar.avatarCount, 99]) {
          expect(CcAvatar.assetPathForIndex(index), isNull);

          await tester.pumpWidget(
            _wrap(CcAvatar(name: 'Maude', avatarIndex: index, size: 34)),
          );
          await tester.pump();

          expect(find.byType(Image), findsNothing, reason: 'index $index');
          expect(find.text('M'), findsOneWidget, reason: 'index $index');
        }
      },
    );

    testWidgets('renders fallback initial cleanly when name is empty', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const CcAvatar(name: '', isOnline: true)));
      await tester.pump();

      expect(find.text('?'), findsOneWidget);
    });
  });
}
