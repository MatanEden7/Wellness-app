import 'package:wellness_app/l10n/app_localizations.dart';

/// The label to show for an exercise's stored `primaryMuscle`.
///
/// `primaryMuscle` is an **id**, not a display string -- 'Chest', 'Quadriceps',
/// 'Core'. It has to be, because `WorkoutTemplateGenerator` selects a session's
/// isolation work by comparing it against its own muscle lists:
///
/// ```dart
/// static const _push = ['Chest', 'Shoulders', 'Triceps'];
/// ...
/// e.primaryMuscle == muscle
/// ```
///
/// Translating the field in place broke exactly that. A Hebrew catalog stored
/// `'חזה'`, nothing matched, and every generated plan came out as compounds
/// only -- 69 isolation exercises in the library and not one of them selected,
/// with the three "variations" identical to each other because there was
/// nothing deeper left to pick. Compounds survived because they are chosen by
/// `movementPattern`, which stayed an id.
///
/// So this is the same contract as `exerciseUnitLabel`: the id stays English in
/// the database, and the label is mapped here at render. See "never translate
/// an id in place" in `docs/REPO_GUIDE.md`.
///
/// An unrecognised value falls through unchanged -- that is a muscle the user
/// typed on their own exercise, and it is already in their words.
String muscleLabel(String? muscle, AppLocalizations l10n) => switch (muscle) {
      'Chest' => l10n.muscleChest,
      'Back' => l10n.muscleBack,
      'Shoulders' => l10n.muscleShoulders,
      'Triceps' => l10n.muscleTriceps,
      'Biceps' => l10n.muscleBiceps,
      'Quadriceps' => l10n.muscleQuadriceps,
      'Hamstrings' => l10n.muscleHamstrings,
      'Glutes' => l10n.muscleGlutes,
      'Calves' => l10n.muscleCalves,
      'Core' => l10n.muscleCore,
      'Cardio' => l10n.muscleCardio,
      'Rehab' => l10n.muscleRehab,
      _ => muscle ?? '',
    };
