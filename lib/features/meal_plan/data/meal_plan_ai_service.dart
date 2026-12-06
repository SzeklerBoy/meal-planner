import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

/// Generates a meal plan for the given preferences.
abstract interface class MealPlanAiService {
  Future<String> generate(MealPlanRequest request);
}
