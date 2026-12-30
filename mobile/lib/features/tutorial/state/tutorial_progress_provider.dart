import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/constants.dart';
import '../data/tutorial_lessons.dart';

class TutorialProgress {
  /// Index of the lesson to open on.
  final int step;

  /// True once a guided hand has been played through.
  final bool completed;

  /// False until the saved progress has been read.
  final bool loaded;

  const TutorialProgress({
    this.step = 0,
    this.completed = false,
    this.loaded = false,
  });

  TutorialProgress copyWith({int? step, bool? completed}) => TutorialProgress(
    step: step ?? this.step,
    completed: completed ?? this.completed,
    loaded: true,
  );
}

class TutorialProgressNotifier extends StateNotifier<TutorialProgress> {
  TutorialProgressNotifier() : super(const TutorialProgress()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || state.loaded) return;
    state = state.copyWith(
      step: (prefs.getInt(AppConstants.tutorialStepKey) ?? 0).clamp(
        0,
        tutorialLessons.length - 1,
      ),
      completed: prefs.getBool(AppConstants.tutorialCompletedKey) ?? false,
    );
  }

  Future<void> setStep(int step) async {
    state = state.copyWith(step: step);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.tutorialStepKey, step);
  }

  /// Also returns to the first lesson, so playing it again starts at the top.
  Future<void> markCompleted() async {
    state = state.copyWith(step: 0, completed: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.tutorialCompletedKey, true);
    await prefs.setInt(AppConstants.tutorialStepKey, 0);
  }
}

final tutorialProgressProvider =
    StateNotifierProvider<TutorialProgressNotifier, TutorialProgress>(
      (ref) => TutorialProgressNotifier(),
    );
