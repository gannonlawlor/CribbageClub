import 'package:flutter/material.dart';

import '../../../config/theme/app_colors.dart';

/// A still cribbage board: two lanes of 120 holes winding through four
/// streets, and the shared hole at 121.
class BoardIllustration extends StatelessWidget {
  final int playerScore;
  final int opponentScore;

  const BoardIllustration({
    super.key,
    this.playerScore = 47,
    this.opponentScore = 38,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      children: [
        Semantics(
          image: true,
          label:
              'A cribbage board. You are at $playerScore, your opponent is '
              'at $opponentScore, and the last hole is 121.',
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.boardPrimary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: AspectRatio(
              aspectRatio: 1.7,
              child: CustomPaint(
                painter: _BoardPainter(
                  colors: colors,
                  playerScore: playerScore,
                  opponentScore: opponentScore,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 20,
          children: [
            _Legend(color: colors.pegPlayer, label: 'You, $playerScore'),
            _Legend(
              color: colors.pegOpponent,
              label: 'Opponent, $opponentScore',
            ),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;

  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 7,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Text(
          label,
          style: TextStyle(
            color: context.appColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _BoardPainter extends CustomPainter {
  final AppColors colors;
  final int playerScore;
  final int opponentScore;

  _BoardPainter({
    required this.colors,
    required this.playerScore,
    required this.opponentScore,
  });

  static const _perStreet = 30;
  static const _streets = 4;

  // Widths in hole pitches: 29 between holes, half a pitch extra after each
  // five, and room past the last street for the 121 hole.
  static const _streetSpan = 29 + 5 * 0.5;
  static const _span = _streetSpan + 2;

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = size.width / (_span + 1);
    final radius = pitch * 0.32;
    final streetHeight = size.height / _streets;
    final laneGap = pitch * 1.15;

    double rowY(int street) => streetHeight * (street + 0.36);

    // Streets alternate direction, so the path winds down the board.
    Offset hole(int score, int lane) {
      final index = score - 1;
      final street = index ~/ _perStreet;
      final along = index % _perStreet;
      final offset = along + (along ~/ 5) * 0.5;
      final fromLeft = street.isEven ? offset : _streetSpan - offset;
      return Offset(
        pitch * (fromLeft + 1.5),
        rowY(street) + (lane == 0 ? -laneGap / 2 : laneGap / 2),
      );
    }

    final track = Paint()..color = colors.textPrimary.withValues(alpha: 0.05);
    final holePaint = Paint()..color = colors.boardHole;

    for (var street = 0; street < _streets; street++) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          pitch * 0.6,
          rowY(street) - laneGap / 2 - pitch * 0.75,
          pitch * (_streetSpan + 2.4),
          rowY(street) + laneGap / 2 + pitch * 0.75,
          Radius.circular(laneGap),
        ),
        track,
      );
      if (street < _streets - 1) {
        _label(
          canvas,
          '${(street + 1) * _perStreet}',
          Offset(
            hole((street + 1) * _perStreet, 0).dx,
            rowY(street) + laneGap / 2 + pitch * 1.0,
          ),
          size.width,
        );
      }
    }

    for (var score = 1; score <= _perStreet * _streets; score++) {
      for (var lane = 0; lane < 2; lane++) {
        canvas.drawCircle(hole(score, lane), radius, holePaint);
      }
    }

    // The fourth street runs right to left, so 121 sits past its left end.
    final finish = Offset(pitch * 0.35, rowY(_streets - 1));
    canvas.drawCircle(finish, radius * 1.5, holePaint);
    canvas.drawCircle(
      finish,
      radius * 1.9,
      Paint()
        ..color = colors.ratingGold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _label(
      canvas,
      '121',
      Offset(pitch * 0.9, rowY(_streets - 1) + laneGap / 2 + pitch * 1.0),
      size.width,
    );

    canvas.drawCircle(
      hole(playerScore, 0),
      radius * 1.7,
      Paint()..color = colors.pegPlayer,
    );
    canvas.drawCircle(
      hole(opponentScore, 1),
      radius * 1.7,
      Paint()..color = colors.pegOpponent,
    );
  }

  /// Draws [text] centred under [top], kept inside the board.
  void _label(Canvas canvas, String text, Offset top, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: colors.textTertiary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = (top.dx - painter.width / 2).clamp(0.0, maxWidth - painter.width);
    painter.paint(canvas, Offset(x, top.dy));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.colors != colors ||
      old.playerScore != playerScore ||
      old.opponentScore != opponentScore;
}
