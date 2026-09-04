import '../../core/app_language.dart';

/// The workout and meal templates that ship with the app.
///
/// These are **not** a second copy of what the generators make. A generated
/// template is fitted to one profile -- its equipment, its injuries, its
/// calorie target -- and is replaced whenever that profile changes. These are
/// the standing, recognisable programmes a user expects to find in a fitness
/// app: a beginner full-body day, an upper/lower split, push/pull/legs. They
/// ignore the profile on purpose, which is exactly why they must never be
/// swept up by regeneration -- see `TemplateOrigin.builtin`.
///
/// ## One language, chosen at seed time
///
/// Both languages are authored side by side here, the same way
/// `starter_foods.dart` and `starter_exercises.dart` do it, because that is the
/// readable place to keep a translation honest. Only one of them ever reaches
/// the database: `AppDatabase.seedCatalogFor` resolves the pair when the user
/// picks a language at onboarding, and the row keeps a single name from then
/// on. That is what stopped a language switch renaming everything mid-plan.
///
/// ## Ids
///
/// Exercise and food ids are the permanent ones from the starter catalogs, so
/// a template row resolves to a real exercise with real macros.
/// `starter_template_test` walks every reference and fails if one dangles --
/// which is the failure mode that matters here, since a template pointing at a
/// missing food renders as a blank line rather than an error.
class StarterWorkoutTemplate {
  const StarterWorkoutTemplate({
    required this.id,
    required this.name,
    required this.nameHe,
    required this.notes,
    required this.notesHe,
    required this.exerciseIds,
    this.sets = 3,
    this.reps = 10,
  });

  final String id;
  final String name;
  final String nameHe;
  final String notes;
  final String notesHe;

  /// Ids from `StarterExerciseLibrary`, in the order they are performed.
  final List<String> exerciseIds;
  final int sets;
  final int reps;

  String nameFor(AppLanguage l) => l == AppLanguage.hebrew ? nameHe : name;
  String notesFor(AppLanguage l) => l == AppLanguage.hebrew ? notesHe : notes;
}

class StarterMealTemplate {
  const StarterMealTemplate({
    required this.id,
    required this.name,
    required this.nameHe,
    required this.description,
    required this.descriptionHe,
    required this.foods,
  });

  final String id;
  final String name;
  final String nameHe;
  final String description;
  final String descriptionHe;

  /// `(food id, amount)`. Amounts are stored quantities -- see
  /// `FoodServingKind`: for a "100g" food 1.0 means 100g, for a piece/tbsp
  /// food 1.0 means one piece or tablespoon.
  final List<(String, double)> foods;

  String nameFor(AppLanguage l) => l == AppLanguage.hebrew ? nameHe : name;
  String descriptionFor(AppLanguage l) =>
      l == AppLanguage.hebrew ? descriptionHe : description;
}

abstract final class StarterTemplateLibrary {
  static const workouts = <StarterWorkoutTemplate>[
    StarterWorkoutTemplate(
      id: 'builtin-workout-1',
      name: 'Full-Body Beginner',
      nameHe: 'גוף מלא למתחילים',
      notes: 'A simple 3x/week starting point covering every major muscle '
          'group.',
      notesHe: 'נקודת פתיחה פשוטה, שלוש פעמים בשבוע, שמכסה כל קבוצת שריר '
          'מרכזית.',
      // Squats, Push-ups, Barbell Rows, Overhead Press, Plank
      exerciseIds: ['8', '1', '6', '12', '16'],
    ),
    StarterWorkoutTemplate(
      id: 'builtin-workout-2',
      name: 'Upper Body (Upper/Lower Split)',
      nameHe: 'פלג גוף עליון (פיצול עליון/תחתון)',
      notes: 'Pair with "Lower Body" on alternating days.',
      notesHe: 'שלבו עם ״פלג גוף תחתון״ בימים לסירוגין.',
      // Bench Press, Barbell Rows, Overhead Press, Bicep Curls, Dips
      exerciseIds: ['2', '6', '12', '14', '15'],
    ),
    StarterWorkoutTemplate(
      id: 'builtin-workout-3',
      name: 'Lower Body (Upper/Lower Split)',
      nameHe: 'פלג גוף תחתון (פיצול עליון/תחתון)',
      notes: 'Pair with "Upper Body" on alternating days.',
      notesHe: 'שלבו עם ״פלג גוף עליון״ בימים לסירוגין.',
      // Squats, Romanian Deadlift, Walking Lunges, Calf Raises
      exerciseIds: ['8', '9', '10', '11'],
    ),
    StarterWorkoutTemplate(
      id: 'builtin-workout-4',
      name: 'Push Day (Push/Pull/Legs)',
      nameHe: 'אימון דחיפה (דחיפה/משיכה/רגליים)',
      notes: 'Chest, shoulders, triceps.',
      notesHe: 'חזה, כתפיים ותלת-ראשי.',
      // Bench Press, Overhead Press, Chest Fly, Lateral Raises, Dips
      exerciseIds: ['2', '12', '3', '13', '15'],
    ),
    StarterWorkoutTemplate(
      id: 'builtin-workout-5',
      name: 'Pull Day (Push/Pull/Legs)',
      nameHe: 'אימון משיכה (דחיפה/משיכה/רגליים)',
      notes: 'Back and biceps.',
      notesHe: 'גב ודו-ראשי.',
      // Deadlift, Pull-ups, Barbell Rows, Lat Pulldown, Bicep Curls
      exerciseIds: ['5', '4', '6', '7', '14'],
      reps: 8,
    ),
    StarterWorkoutTemplate(
      id: 'builtin-workout-6',
      name: 'Leg Day (Push/Pull/Legs)',
      nameHe: 'אימון רגליים (דחיפה/משיכה/רגליים)',
      notes: 'Quads, hamstrings, glutes, calves.',
      notesHe: 'ארבע-ראשי, ירך אחורית, ישבן ותאומים.',
      // Squats, Romanian Deadlift, Walking Lunges, Calf Raises
      exerciseIds: ['8', '9', '10', '11'],
      sets: 4,
      reps: 8,
    ),
  ];

  static const meals = <StarterMealTemplate>[
    StarterMealTemplate(
      id: 'builtin-meal-1',
      name: 'Balanced Breakfast',
      nameHe: 'ארוחת בוקר מאוזנת',
      description: 'Oats, Greek yogurt, banana, and blueberries.',
      descriptionHe: 'שיבולת שועל, יוגורט יווני, בננה ואוכמניות.',
      foods: [('15', 0.6), ('9', 1.5), ('32', 1), ('35', 0.5)],
    ),
    StarterMealTemplate(
      id: 'builtin-meal-2',
      name: 'High-Protein Lunch',
      nameHe: 'ארוחת צהריים עתירת חלבון',
      description: 'Chicken breast, brown rice, and broccoli.',
      descriptionHe: 'חזה עוף, אורז מלא וברוקולי.',
      foods: [('1', 1.5), ('13', 1.5), ('23', 1.0), ('40', 1)],
    ),
    StarterMealTemplate(
      id: 'builtin-meal-3',
      name: 'Post-Workout Recovery',
      nameHe: 'התאוששות אחרי אימון',
      description: 'Turkey breast, sweet potato, and spinach.',
      descriptionHe: 'חזה הודו, בטטה ותרד.',
      foods: [('4', 1.2), ('19', 1.5), ('24', 0.5)],
    ),
    StarterMealTemplate(
      id: 'builtin-meal-4',
      name: 'Light Dinner',
      nameHe: 'ארוחת ערב קלה',
      description: 'Salmon, quinoa, zucchini, and tomato.',
      descriptionHe: 'סלמון, קינואה, קישוא ועגבנייה.',
      foods: [('2', 1.2), ('16', 1.0), ('30', 1.0), ('27', 1.0)],
    ),
    StarterMealTemplate(
      id: 'builtin-meal-5',
      name: 'Veggie Power Bowl',
      nameHe: 'קערת חלבון צמחית',
      description: 'Tofu, chickpeas, kale, and avocado.',
      descriptionHe: 'טופו, גרגרי חומוס, קייל ואבוקדו.',
      foods: [('8', 1.0), ('22', 1.0), ('25', 0.5), ('36', 0.5), ('40', 1)],
    ),
  ];
}
