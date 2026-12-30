import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/auth/auth_provider.dart';
import '../../../core/services/local_game_history_provider.dart';
import '../../../shared/utils/navigation.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../../shared/widgets/cc_dialog.dart';
import '../../../shared/widgets/cc_screen.dart';
import '../../game/state/game_providers.dart';
import '../data/tutorial_deck.dart';
import '../data/tutorial_lessons.dart';
import '../state/tutorial_progress_provider.dart';
import '../widgets/lesson_page.dart';

/// The lessons, one page each, ending at the guided hand. Opens on the lesson
/// it was last left at.
class TutorialScreen extends ConsumerStatefulWidget {
  const TutorialScreen({super.key});

  @override
  ConsumerState<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends ConsumerState<TutorialScreen> {
  PageController? _pages;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    ref.read(tutorialProgressProvider.notifier).setStep(step);
    _pages!.animateToPage(
      step,
      duration: const Duration(milliseconds: 160),
      curve: const Cubic(0.2, 0, 0, 1),
    );
  }

  /// There is one slot for an unfinished bot game, so check before the guided
  /// hand takes it.
  Future<void> _playGuidedHand() async {
    final active = await ref
        .read(localGameHistoryServiceProvider)
        .getActiveGame();
    if (!mounted) return;
    if (active != null && !isTutorialGame(active.gameState.gameId)) {
      final replace = await showCcDialog<bool>(
        context: context,
        builder: (dialogContext) => CcDialog(
          title: 'Replace your bot game?',
          showCloseButton: false,
          actions: [
            CcSecondaryButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            CcPrimaryButton(
              label: 'Replace',
              height: 44,
              fontSize: 14,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
          child: Text(
            'You have an unfinished game against a bot. Starting the guided '
            'hand discards it.',
            style: TextStyle(
              color: dialogContext.appColors.textSecondary,
              fontSize: 14,
              height: 1.35,
            ),
          ),
        ),
      );
      if (replace != true || !mounted) return;
    }

    final auth = ref.read(authProvider);
    final game = ref
        .read(localGameServiceProvider)
        .createScriptedGame(
          humanPlayerId: auth.userId ?? 'local_player',
          humanPlayerName: auth.username ?? 'Player',
          deck: tutorialDeck,
        );
    ref.invalidate(activeLocalGameProvider);
    // Replaces the lessons, so leaving the table goes back to where the
    // tutorial was opened from.
    context.pushReplacement('/game/${game.gameId}');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final progress = ref.watch(tutorialProgressProvider);
    if (progress.loaded) {
      _pages ??= PageController(initialPage: progress.step);
    }
    final last = tutorialLessons.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                CcScreenHeader(
                  title: 'Learn cribbage',
                  onBack: () => context.backOrHome(),
                  actions: [
                    if (progress.loaded && progress.step < last)
                      TextButton(
                        onPressed: () => _goTo(progress.step + 1),
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            color: colors.textTertiary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                if (progress.loaded) ...[
                  _ProgressRail(step: progress.step),
                  Expanded(
                    child: PageView.builder(
                      controller: _pages,
                      // Buttons only: a sideways swipe belongs to the back
                      // gesture.
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: tutorialLessons.length,
                      itemBuilder: (context, index) => LessonPage(
                        lesson: tutorialLessons[index],
                        actionLabel: index == last
                            ? 'Play a guided hand'
                            : 'Continue',
                        onAction: index == last
                            ? _playGuidedHand
                            : () => _goTo(index + 1),
                        onBack: index == 0 ? null : () => _goTo(index - 1),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressRail extends StatelessWidget {
  final int step;

  const _ProgressRail({required this.step});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: 'Lesson ${step + 1} of ${tutorialLessons.length}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
        child: Row(
          spacing: 4,
          children: [
            for (var i = 0; i < tutorialLessons.length; i++)
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? colors.accent : colors.surfaceDim,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
