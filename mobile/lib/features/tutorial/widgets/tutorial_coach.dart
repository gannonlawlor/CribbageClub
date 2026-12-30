import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/models/game_history_event.dart';
import '../../../core/models/game_state.dart';
import '../../../core/services/local_game_history_provider.dart';
import '../../../shared/utils/navigation.dart';
import '../../game/state/game_providers.dart';
import '../data/tutorial_coach_line.dart';
import '../state/tutorial_progress_provider.dart';
import 'tutorial_dialogs.dart';

/// One line of narration for the guided game, between the table and the
/// controls. It watches the game and never acts on it.
class TutorialCoachStrip extends ConsumerWidget {
  final String gameId;

  const TutorialCoachStrip({super.key, required this.gameId});

  static String _humanId(GameState gs) =>
      gs.players.firstWhere((p) => !p.id.startsWith('ai_')).id;

  static String _scoreLine(GameState gs) {
    final id = _humanId(gs);
    final me = gs.players.firstWhere((p) => p.id == id);
    final bot = gs.players.firstWhere((p) => p.id != id);
    return 'You ${me.score}, bot ${bot.score}.';
  }

  void _onUpdate(
    BuildContext context,
    WidgetRef ref,
    GameState? before,
    GameState? now,
  ) {
    if (now == null) return;
    final playedOut =
        now.stage == GameStage.gameOver &&
        before?.stage != GameStage.gameOver &&
        !now.history.any((e) => e is GameForfeited);
    final justFinished =
        guidedHandFinished(now) &&
        (before == null || !guidedHandFinished(before));
    if (playedOut || justFinished) {
      ref.read(tutorialProgressProvider.notifier).markCompleted();
    }
    if (playedOut) {
      showTutorialCompleteDialog(context, result: _scoreLine(now));
    }
  }

  /// Leaves the table and drops the game. Resigning would put a loss on the
  /// player's record, and upload it.
  Future<void> _end(BuildContext context, WidgetRef ref, GameState gs) async {
    if (guidedHandFinished(gs)) {
      await showTutorialCompleteDialog(context, result: _scoreLine(gs));
    } else if (!await confirmEndTutorial(context)) {
      return;
    }
    if (!context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    context.backOrHome();
    // Once the table is gone nothing saves the game again.
    await WidgetsBinding.instance.endOfFrame;
    await container
        .read(localGameHistoryServiceProvider)
        .discardActiveGame(gameId);
    container.invalidate(activeLocalGameProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      localGameNotifierProvider(gameId),
      (before, now) =>
          _onUpdate(context, ref, before?.gameState, now.gameState),
    );
    final gs = ref.watch(localGameNotifierProvider(gameId)).gameState;
    if (gs == null || gs.stage == GameStage.gameOver) {
      return const SizedBox.shrink();
    }

    final colors = context.appColors;
    final finished = guidedHandFinished(gs);
    // On a short phone the table needs the room more than the strip does.
    final compact = MediaQuery.sizeOf(context).height < 720;
    return MediaQuery.withClampedTextScaling(
      // Beyond this the strip would push the table off a small screen.
      maxScaleFactor: 1.3,
      child: Container(
        margin: EdgeInsets.only(bottom: compact ? 2 : 8),
        padding: EdgeInsets.fromLTRB(12, compact ? 2 : 8, 4, compact ? 2 : 8),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Expanded(
              // A steady height, so the table above holds still as the line
              // changes.
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 44 : 51),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      tutorialCoachLine(gs, _humanId(gs)),
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: compact ? 12 : 13,
                        height: compact ? 1.22 : 1.3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => _end(context, ref, gs),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                finished ? 'Finish\ntutorial' : 'End\ntutorial',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textTertiary,
                  fontSize: 11.5,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
