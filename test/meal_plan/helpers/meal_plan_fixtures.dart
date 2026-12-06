import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

/// A request with test-friendly defaults: vegan, 3 days, 3 meals.
MealPlanRequest request({
  Diet diet = Diet.vegan,
  PlanLength length = PlanLength.threeDays,
  MealsPerDay meals = MealsPerDay.three,
  List<String> excluded = const [],
}) {
  return MealPlanRequest(
    diet: diet,
    length: length,
    mealsPerDay: meals,
    excludedIngredients: excluded,
  );
}

/// Vegan meals without mushrooms, so a plan built from them is valid for
/// every diet and for a "mushrooms" exclusion.
const Map<MealType, Map<String, dynamic>> _fixtureMeals = {
  MealType.breakfast: {
    'name': 'Oat porridge',
    'calories': 350,
    'ingredients': ['rolled oats', 'oat milk', 'blueberries'],
  },
  MealType.lunch: {
    'name': 'Lentil soup',
    'calories': 420,
    'ingredients': ['red lentils', 'carrots', 'onion'],
  },
  MealType.dinner: {
    'name': 'Bean chili',
    'calories': 580,
    'ingredients': ['kidney beans', 'tomato', 'rice'],
  },
};

/// A valid plan as a JSON map, in the shape the backend sends.
///
/// A map instead of a string, so a test can break one field and then call
/// `jsonEncode`.
Map<String, dynamic> validPlanMap({
  int days = 3,
  MealsPerDay meals = MealsPerDay.three,
}) {
  return {
    'days': [
      for (var day = 1; day <= days; day++)
        {
          'day': day,
          'meals': [
            for (final type in meals.mealTypes)
              {
                'type': type.jsonValue,
                ..._fixtureMeals[type]!,
                'ingredients': [
                  ...(_fixtureMeals[type]!['ingredients'] as List<String>),
                ],
              },
          ],
        },
    ],
  };
}

String validPlanJson({int days = 3, MealsPerDay meals = MealsPerDay.three}) {
  return jsonEncode(validPlanMap(days: days, meals: meals));
}

/// The meals of [day] (1-based) in a map from [validPlanMap].
List<Map<String, dynamic>> mealsOf(Map<String, dynamic> plan, int day) {
  final days = plan['days'] as List;
  return ((days[day - 1] as Map<String, dynamic>)['meals'] as List)
      .cast<Map<String, dynamic>>();
}

/// The backend answered with an HTTP error.
DioException serverError([int status = 503]) {
  final options = RequestOptions(path: '/meal-plans');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: options, statusCode: status),
  );
}

/// The backend could not be reached.
DioException connectionError() {
  return DioException(
    requestOptions: RequestOptions(path: '/meal-plans'),
    type: DioExceptionType.connectionError,
  );
}
