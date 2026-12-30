import 'package:flutter/material.dart';

import '../../../config/theme/app_colors.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../data/tutorial_lessons.dart';
import 'board_illustration.dart';
import 'counting_exercise.dart';
import 'discard_exercise.dart';
import 'exercise_parts.dart';
import 'fifteen_exercise.dart';
import 'pegging_exercise.dart';
import 'run_exercise.dart';

/// One lesson: title, copy, its exercise or picture, and the button onward.
class LessonPage extends StatefulWidget {
  final TutorialLesson lesson;
  final String actionLabel;
  final VoidCallback onAction;

  /// Null on the first lesson.
  final VoidCallback? onBack;

  const LessonPage({
    super.key,
    required this.lesson,
    required this.actionLabel,
    required this.onAction,
    this.onBack,
  });

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  late bool _ready = !widget.lesson.hasExercise;

  void _solved() {
    if (!_ready) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final lesson = widget.lesson;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  lesson.title,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 24,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final paragraph in lesson.body) ...[
                  const SizedBox(height: 12),
                  Text(
                    paragraph,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 15,
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                switch (lesson.visual) {
                  LessonVisual.board => const BoardIllustration(),
                  LessonVisual.fifteens => FifteenExercise(onSolved: _solved),
                  LessonVisual.runs => RunExercise(onSolved: _solved),
                  LessonVisual.discard => DiscardExercise(onSolved: _solved),
                  LessonVisual.cut => const _HeelsPicture(),
                  LessonVisual.pegging => PeggingExercise(onSolved: _solved),
                  LessonVisual.counting => CountingExercise(onSolved: _solved),
                  LessonVisual.guidedHand => const SizedBox.shrink(),
                },
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            spacing: 10,
            children: [
              if (widget.onBack != null)
                SizedBox(
                  width: 92,
                  child: CcSecondaryButton(
                    label: 'Back',
                    height: 50,
                    onPressed: widget.onBack,
                  ),
                ),
              Expanded(
                child: CcPrimaryButton(
                  label: widget.actionLabel,
                  height: 50,
                  fontSize: 16,
                  onPressed: _ready ? widget.onAction : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeelsPicture extends StatelessWidget {
  const _HeelsPicture();

  @override
  Widget build(BuildContext context) {
    return const Column(
      spacing: 14,
      children: [
        ExerciseCards(cards: [heelsCard], maxCardWidth: 84),
        ExerciseFeedback('A jack on the cut: 2 for the dealer.'),
      ],
    );
  }
}
