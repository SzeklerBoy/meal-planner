import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_ai_service.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_repository.dart';
import 'package:meal_planner/features/meal_plan/data/mock_meal_plan_ai_service.dart';

final mealPlanAiServiceProvider = Provider<MealPlanAiService>(
  (ref) => MockMealPlanAiService(),
);

final mealPlanRepositoryProvider = Provider<MealPlanRepository>(
  (ref) => MealPlanRepository(ref.watch(mealPlanAiServiceProvider)),
);
