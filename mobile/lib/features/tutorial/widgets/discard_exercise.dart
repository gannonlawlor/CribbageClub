import 'package:flutter/material.dart';

import '../../../core/models/card.dart';
import '../data/tutorial_lessons.dart';
import '../data/tutorial_scoring.dart';
import 'exercise_parts.dart';

/// What throwing [thrown] from the lesson hand does.
String discardFeedback(Set<PlayingCard> thrown) {
  final keep = discardHand.where((c) => !thrown.contains(c)).toList();
  final points = pointsInKeep(keep);
  final names = keep.map((c) => c.rank.display).join('-');

  if (thrown.length == bestDiscard.length && thrown.containsAll(bestDiscard)) {
    return '$names holds ${pointsLabel(points)}: three fifteens and a run of '
        'three. The 2 and 8 give the crib little.';
  }
  final held = points == 0
      ? '$names holds nothing yet.'
      : '$names holds ${pointsLabel(points)}.';
  final warning = thrown.any((c) => c.rank == Rank.five)
      ? ' A 5 makes 15 with every ten and face card, so it helps the crib.'
      : '';
  return '$held$warning Another throw keeps 9.';
}

/// Pick two of six for the opponent's crib. Any pick gets feedback, and
/// another can be tried.
class DiscardExercise extends StatefulWidget {
  final VoidCallback onSolved;

  const DiscardExercise({super.key, required this.onSolved});

  @override
  State<DiscardExercise> createState() => _DiscardExerciseState();
}

class _DiscardExerciseState extends State<DiscardExercise> {
  final _selected = <PlayingCard>{};

  void _toggle(PlayingCard card) {
    setState(() {
      if (_selected.remove(card)) return;
      if (_selected.length == 2) _selected.clear();
      _selected.add(card);
    });
    if (_selected.length == 2) widget.onSolved();
  }

  @override
  Widget build(BuildContext context) {
    final done = _selected.length == 2;
    return Column(
      spacing: 16,
      children: [
        ExerciseCards(cards: discardHand, selected: _selected, onTap: _toggle),
        ExerciseFeedback(
          done
              ? discardFeedback(_selected)
              : 'Tap ${_selected.isEmpty ? 'two cards' : 'one more card'} '
                    'to throw.',
          success: done && _selected.containsAll(bestDiscard),
        ),
      ],
    );
  }
}
