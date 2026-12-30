import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/services/settings_provider.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../../shared/widgets/cc_dialog.dart';

/// Asks before taking the Learn tile off the home screen.
Future<void> showRemoveLearnTileDialog(BuildContext context, WidgetRef ref) {
  return showCcDialog(
    context: context,
    builder: (dialogContext) => CcDialog(
      title: 'Remove from home?',
      showCloseButton: false,
      actions: [
        CcSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(dialogContext),
        ),
        CcPrimaryButton(
          label: 'Remove',
          height: 44,
          fontSize: 14,
          onPressed: () {
            ref.read(settingsProvider.notifier).setShowLearnTile(false);
            Navigator.pop(dialogContext);
          },
        ),
      ],
      child: _DialogText('You can find it again under Settings.'),
    ),
  );
}

/// Shown when the tutorial is over. [result] is the score line.
Future<void> showTutorialCompleteDialog(
  BuildContext context, {
  required String result,
}) {
  return showCcDialog(
    context: context,
    builder: (dialogContext) => Consumer(
      builder: (context, ref, _) => CcDialog(
        title: 'Tutorial complete',
        showCloseButton: false,
        actions: [
          CcPrimaryButton(
            label: 'Done',
            height: 44,
            fontSize: 14,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DialogText(
              '$result\nYou know enough to play. The easy bot is a good next '
              'step.',
            ),
            if (ref.watch(settingsProvider).showLearnTile)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () =>
                    ref.read(settingsProvider.notifier).setShowLearnTile(false),
                child: Text(
                  'Remove the Learn tile from home',
                  style: TextStyle(
                    color: context.appColors.textTertiary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: _DialogText(
                  'The Learn tile is off your home screen. The tutorial is '
                  'still under Settings.',
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// True if the player confirms leaving before the guided hand is finished.
Future<bool> confirmEndTutorial(BuildContext context) async {
  final end = await showCcDialog<bool>(
    context: context,
    builder: (dialogContext) => CcDialog(
      title: 'End the tutorial?',
      showCloseButton: false,
      actions: [
        CcSecondaryButton(
          label: 'End',
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
        CcPrimaryButton(
          label: 'Keep playing',
          height: 44,
          fontSize: 14,
          onPressed: () => Navigator.pop(dialogContext, false),
        ),
      ],
      child: const _DialogText(
        'This game is discarded and does not count in your record.',
      ),
    ),
  );
  return end ?? false;
}

class _DialogText extends StatelessWidget {
  final String text;

  const _DialogText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: context.appColors.textSecondary,
        fontSize: 14,
        height: 1.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
