import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';

/// Dietary preference of the user.
enum Diet {
  regular('Regular'),
  vegetarian('Vegetarian'),
  vegan('Vegan');

  const Diet(this.label);

  final String label;

  String get jsonValue => name;
}

/// Supported plan lengths.
enum PlanLength {
  oneDay(1),
  threeDays(3),
  sevenDays(7);

  const PlanLength(this.days);

  final int days;
}

/// Supported number of meals per day, and which meals they are.
enum MealsPerDay {
  two(2, [MealType.lunch, MealType.dinner]),
  three(3, [MealType.breakfast, MealType.lunch, MealType.dinner]);

  const MealsPerDay(this.count, this.mealTypes);

  final int count;

  /// The meal slots every day must contain, in display order.
  final List<MealType> mealTypes;
}

/// The preferences a meal plan is generated from.
///
/// [excludedIngredients] comes from a free text field, so it is normalized
/// here: only letters, spaces, hyphens and
/// apostrophes are kept, entries are trimmed, lowercased, de-duplicated and
/// limited in length and number. It is always sent as a data field, never
/// mixed into an instruction text.
class MealPlanRequest {
  MealPlanRequest({
    required this.diet,
    required this.length,
    required this.mealsPerDay,
    Iterable<String> excludedIngredients = const [],
  }) : excludedIngredients = normalizeExcludedIngredients(excludedIngredients);

  static const int maxExcludedIngredients = 10;

  static const int maxIngredientLength = 30;

  static const int minIngredientLength = 2;

  final Diet diet;
  final PlanLength length;
  final MealsPerDay mealsPerDay;

  /// Normalized, unmodifiable list of excluded ingredients.
  final List<String> excludedIngredients;

  Map<String, dynamic> toJson() => {
    'diet': diet.jsonValue,
    'days': length.days,
    'meals_per_day': mealsPerDay.count,
    'excluded_ingredients': excludedIngredients,
  };

  static final RegExp _disallowed = RegExp(r"[^\p{L}\s'-]", unicode: true); /// Only letters, spaces, hyphens and apostrophes are allowed in ingredient names.
  static final RegExp _whitespace = RegExp(r'\s+'); // Collapses multiple whitespace characters into a single space.

  /// Cleans one free-text entry; returns `null` if nothing usable is left.
  static String? normalizeIngredient(String raw) {
    final cleaned = raw
        .replaceAll(_disallowed, ' ')
        .replaceAll(_whitespace, ' ')
        .trim()
        .toLowerCase();
    if (cleaned.length < minIngredientLength ||
        cleaned.length > maxIngredientLength) {
      return null;
    }
    return cleaned;
  }

  /// Normalizes every entry, drops unusable ones and duplicates (keeping the
  /// first occurrence) and keeps at most [maxExcludedIngredients].
  ///
  /// Entries over the limits are dropped rather than cut, because a shortened
  /// name could exclude something else. The form enforces the same limits,
  /// so in practice nothing is dropped silently.
  static List<String> normalizeExcludedIngredients(Iterable<String> raw) {
    final result = <String>[];
    for (final entry in raw) {
      final normalized = normalizeIngredient(entry);
      if (normalized == null || result.contains(normalized)) continue;
      result.add(normalized);
      if (result.length == maxExcludedIngredients) break;
    }
    return List.unmodifiable(result);
  }
}
