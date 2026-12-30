import 'package:flutter/material.dart';

import '../../../core/models/card.dart';
import '../data/tutorial_lessons.dart';
import '../data/tutorial_scoring.dart';
import 'exercise_parts.dart';

/// Tap any cards that total 15.
class FifteenExercise extends StatefulWidget {
  final VoidCallback onSolved;

  const FifteenExercise({super.key, required this.onSolved});

  @override
  State<FifteenExercise> createState() => _FifteenExerciseState();
}

class _FifteenExerciseState extends State<FifteenExercise> {
  final _selected = <PlayingCard>{};

  void _toggle(PlayingCard card) {
    setState(() {
      if (!_selected.remove(card)) _selected.add(card);
    });
    if (countOf(_selected) == 15) widget.onSolved();
  }

  @override
  Widget build(BuildContext context) {
    final total = countOf(_selected);
    final text = total == 0
        ? 'Tap a card to start.'
        : total == 15
        ? '${_selected.map((c) => c.rank.peggingValue).join(' + ')} = 15, '
              'for 2 points.'
        : total > 15
        ? 'That is $total. Tap a card again to put it back.'
        : 'That is $total so far.';
    return Column(
      spacing: 16,
      children: [
        ExerciseCards(cards: fifteenCards, selected: _selected, onTap: _toggle),
        ExerciseFeedback(text, success: total == 15),
      ],
    );
  }
}
