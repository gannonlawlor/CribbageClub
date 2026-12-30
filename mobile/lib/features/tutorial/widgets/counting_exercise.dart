import 'package:flutter/material.dart';

import '../../../shared/widgets/cc_buttons.dart';
import '../data/tutorial_lessons.dart';
import 'exercise_parts.dart';

/// Count a fixed hand and cut, one kind of score at a time.
class CountingExercise extends StatefulWidget {
  final VoidCallback onSolved;

  const CountingExercise({super.key, required this.onSolved});

  @override
  State<CountingExercise> createState() => _CountingExerciseState();
}

class _CountingExerciseState extends State<CountingExercise> {
  int _step = 0;
  int _total = 0;
  String _feedback = '';

  bool get _done => _step == countingSteps.length;

  void _answer(int points) {
    final step = countingSteps[_step];
    setState(() {
      if (points != step.answer) {
        _feedback = 'Not $points. Include the cut card and look again.';
        return;
      }
      _step++;
      _total += points;
      _feedback = step.explanation;
      if (_done) _feedback += ' The hand is worth $_total.';
    });
    if (_done) widget.onSolved();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Five equal cards: four with 8px gaps, then the cut set apart.
            final width = ((constraints.maxWidth - 24 - 20) / 5).clamp(
              0.0,
              60.0,
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 20,
              children: [
                SizedBox(
                  width: width * 4 + 24,
                  child: const Column(
                    spacing: 6,
                    children: [
                      ExerciseCaption('Your hand'),
                      ExerciseCards(cards: countingHand),
                    ],
                  ),
                ),
                SizedBox(
                  width: width,
                  child: const Column(
                    spacing: 6,
                    children: [
                      ExerciseCaption('Cut'),
                      ExerciseCards(cards: [countingCut]),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        ExerciseCaption('Total $_total'),
        const SizedBox(height: 6),
        ExerciseFeedback(
          [
            if (_feedback.isNotEmpty) _feedback,
            if (!_done) countingSteps[_step].question,
          ].join('\n'),
          success: _done,
        ),
        const SizedBox(height: 10),
        if (!_done)
          Row(
            spacing: 8,
            children: [
              for (final option in countingSteps[_step].options)
                Expanded(
                  child: CcSecondaryButton(
                    label: '$option',
                    onPressed: () => _answer(option),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
