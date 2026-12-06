import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/domain/ingredient_rules.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

class MealPlanValidator {
  const MealPlanValidator();

  /// Upper bound for one meal; anything above is treated as nonsense.
  static const int maxCaloriesPerMeal = 3000;

  void validate(MealPlan plan, MealPlanRequest request) {
    final expectedDays = request.length.days;
    if (plan.days.length != expectedDays) {
      _fail('expected $expectedDays days, got ${plan.days.length}');
    }

    for (var i = 0; i < plan.days.length; i++) {
      final day = plan.days[i];
      if (day.day != i + 1) {
        _fail('days[$i]: expected day ${i + 1}, got day ${day.day}');
      }
      _validateMealSlots(day, request.mealsPerDay);
      for (final meal in day.meals) {
        _validateMeal(meal, day.day, request);
      }
    }
  }

  /// Each day must contain exactly the requested slots (in any order).
  void _validateMealSlots(MealPlanDay day, MealsPerDay mealsPerDay) {
    final expected = mealsPerDay.mealTypes.map((t) => t.jsonValue).toList()
      ..sort();
    final actual = day.meals.map((m) => m.type.jsonValue).toList()..sort();
    if (expected.join(',') != actual.join(',')) {
      _fail(
        'day ${day.day}: expected meals ${expected.join(', ')}, '
        'got ${actual.isEmpty ? 'none' : actual.join(', ')}',
      );
    }
  }

  void _validateMeal(PlannedMeal meal, int day, MealPlanRequest request) {
    final where = 'day $day ${meal.type.jsonValue} "${meal.name}"';

    if (meal.calories <= 0 || meal.calories > maxCaloriesPerMeal) {
      _fail('$where: implausible calories ${meal.calories}');
    }
    if (meal.ingredients.isEmpty) {
      _fail('$where: no ingredients, diet and exclusions cannot be checked');
    }

    // The name is checked too: an AI may answer "Chicken salad" with
    // ingredients that leave the chicken out. A name like "Mushroom-free
    // stew" is then rejected as well, an acceptable false positive for a
    // safety check.
    for (final text in [meal.name, ...meal.ingredients]) {
      final dietProblem = IngredientRules.dietViolation(text, request.diet);
      if (dietProblem != null) {
        _fail(
          '$where: "$text" ($dietProblem) is not ${request.diet.jsonValue}',
        );
      }

      final excluded = IngredientRules.excludedMatch(
        text,
        request.excludedIngredients,
      );
      if (excluded != null) {
        _fail('$where: "$text" contains excluded "$excluded"');
      }
    }
  }

  Never _fail(String details) => throw InvalidMealPlanFailure(details);
}
