import 'package:flutter/material.dart';

import '../../../config/constants.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/models/card.dart';
import '../../game/widgets/card_widget.dart';
import '../data/tutorial_scoring.dart';

/// A row of cards sized to fit the page, tappable when [onTap] is given.
class ExerciseCards extends StatelessWidget {
  final List<PlayingCard> cards;
  final Set<PlayingCard> selected;
  final ValueChanged<PlayingCard>? onTap;
  final double maxCardWidth;

  /// Lays the cards out as if there were at least this many, so a hand keeps
  /// its card size as it empties.
  final int minSlots;

  const ExerciseCards({
    super.key,
    required this.cards,
    this.selected = const {},
    this.onTap,
    this.maxCardWidth = 60,
    this.minSlots = 1,
  });

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final slots = cards.length > minSlots ? cards.length : minSlots;
        final width = ((constraints.maxWidth - _gap * (slots - 1)) / slots)
            .clamp(0.0, maxCardWidth);
        final height = width / AppConstants.cardAspectRatio;
        return SizedBox(
          // Headroom for the 8px lift on a selected card.
          height: height + 10,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: _gap,
            children: [
              for (final card in cards)
                Semantics(
                  button: onTap != null,
                  selected: selected.contains(card),
                  label: '${rankName(card.rank)} of ${card.suit.name}',
                  excludeSemantics: true,
                  onTap: onTap == null ? null : () => onTap!(card),
                  child: CardWidget(
                    key: ValueKey(card),
                    card: card,
                    width: width,
                    height: height,
                    selected: selected.contains(card),
                    enabled: onTap != null,
                    onTap: onTap == null ? null : () => onTap!(card),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The line under an exercise that says how it is going. Holds three lines of
/// height so the page doesn't shift as it changes.
class ExerciseFeedback extends StatelessWidget {
  final String text;
  final bool success;

  const ExerciseFeedback(this.text, {super.key, this.success = false});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: success ? colors.success : colors.textSecondary,
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Small uppercase label over a group of cards.
class ExerciseCaption extends StatelessWidget {
  final String text;

  const ExerciseCaption(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.appColors.textTertiary,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.7,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
