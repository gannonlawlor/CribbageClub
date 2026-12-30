import 'package:flutter/material.dart';

import '../../../core/models/card.dart';
import '../data/pegging_drill.dart';
import 'exercise_parts.dart';

/// A short scripted pegging exchange.
class PeggingExercise extends StatefulWidget {
  final VoidCallback onSolved;

  const PeggingExercise({super.key, required this.onSolved});

  @override
  State<PeggingExercise> createState() => _PeggingExerciseState();
}

class _PeggingExerciseState extends State<PeggingExercise> {
  final _drill = PeggingDrill();

  void _play(PlayingCard card) {
    setState(() => _drill.play(card));
    if (_drill.isDone) widget.onSolved();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ExerciseCaption('Count ${_drill.count}'),
        const SizedBox(height: 6),
        ExerciseCards(cards: _drill.pile, maxCardWidth: 48, minSlots: 4),
        const SizedBox(height: 14),
        ExerciseFeedback(_drill.message, success: _drill.isDone),
        const SizedBox(height: 10),
        if (!_drill.isDone) ...[
          const ExerciseCaption('Your cards'),
          const SizedBox(height: 6),
          ExerciseCards(cards: _drill.hand, minSlots: 4, onTap: _play),
        ],
      ],
    );
  }
}
