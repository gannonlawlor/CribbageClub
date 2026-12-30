import 'package:flutter/material.dart';

import '../../../core/models/card.dart';
import '../data/tutorial_lessons.dart';
import '../data/tutorial_scoring.dart';
import 'exercise_parts.dart';

/// Tap the run of four hidden in the row.
class RunExercise extends StatefulWidget {
  final VoidCallback onSolved;

  const RunExercise({super.key, required this.onSolved});

  @override
  State<RunExercise> createState() => _RunExerciseState();
}

class _RunExerciseState extends State<RunExercise> {
  final _selected = <PlayingCard>{};

  bool get _solved => _selected.length == 4 && isRun(_selected);

  void _toggle(PlayingCard card) {
    setState(() {
      if (!_selected.remove(card)) _selected.add(card);
    });
    if (_solved) widget.onSolved();
  }

  @override
  Widget build(BuildContext context) {
    final text = _solved
        ? '9-10-J-Q is a run of four, for 4 points.'
        : isRun(_selected)
        ? 'A run of three, for 3 points. One more card extends it.'
        : _selected.length >= 3
        ? 'Those are not all in a row. Tap a card again to put it back.'
        : 'The order on the table does not matter.';
    return Column(
      spacing: 16,
      children: [
        ExerciseCards(cards: runCards, selected: _selected, onTap: _toggle),
        ExerciseFeedback(text, success: _solved),
      ],
    );
  }
}
