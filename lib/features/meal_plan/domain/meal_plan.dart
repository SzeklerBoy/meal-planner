/// The slot a planned meal fills in a day.
enum MealType {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner');

  const MealType(this.label);

  final String label;

  /// The value used in the JSON exchanged with the (mock) backend.
  String get jsonValue => name;

  /// Parses [value] case-insensitively; returns `null` for unknown types.
  static MealType? tryParse(String value) {
    final normalized = value.trim().toLowerCase();
    for (final type in values) {
      if (type.jsonValue == normalized) return type;
    }
    return null;
  }
}

/// One meal of a generated plan.
class PlannedMeal {
  const PlannedMeal({
    required this.type,
    required this.name,
    required this.calories,
    required this.ingredients,
  });

  final MealType type;
  final String name;
  final int calories;
  final List<String> ingredients;
}

/// One day of a generated plan. [day] is 1-based.
class MealPlanDay {
  const MealPlanDay({required this.day, required this.meals});

  final int day;
  final List<PlannedMeal> meals;

  /// Sum of the calories of every meal on this day.
  int get totalCalories => meals.fold(0, (sum, meal) => sum + meal.calories);
}

/// A generated meal plan, already parsed and validated.
class MealPlan {
  const MealPlan({required this.days});

  final List<MealPlanDay> days;

  /// Sum of the calories of the whole plan.
  int get totalCalories => days.fold(0, (sum, day) => sum + day.totalCalories);
}
