import 'dart:convert';

import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';

/// Every problem is reported as an [InvalidMealPlanFailure].
class MealPlanParser {
  const MealPlanParser();

  MealPlan parse(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException catch (e) {
      throw InvalidMealPlanFailure('Not valid JSON: ${e.message}');
    }

    final root = _map(json, 'response');
    final days = _list(root['days'], 'days');
    return MealPlan(
      days: List.unmodifiable([
        for (var i = 0; i < days.length; i++) _parseDay(days[i], 'days[$i]'),
      ]),
    );
  }

  MealPlanDay _parseDay(Object? value, String path) {
    final json = _map(value, path);
    final day = json['day'];
    if (day is! int) _fail('$path.day', 'an integer', day);

    final meals = _list(json['meals'], '$path.meals');
    return MealPlanDay(
      day: day,
      meals: List.unmodifiable([
        for (var i = 0; i < meals.length; i++)
          _parseMeal(meals[i], '$path.meals[$i]'),
      ]),
    );
  }

  PlannedMeal _parseMeal(Object? value, String path) {
    final json = _map(value, path);

    final typeValue = json['type'];
    final type = typeValue is String ? MealType.tryParse(typeValue) : null;
    if (type == null) {
      _fail('$path.type', 'breakfast, lunch or dinner', typeValue);
    }

    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      _fail('$path.name', 'a non-empty string', name);
    }

    final ingredients = _list(json['ingredients'], '$path.ingredients');
    final ingredientNames = <String>[];
    for (var i = 0; i < ingredients.length; i++) {
      final ingredient = ingredients[i];
      if (ingredient is! String || ingredient.trim().isEmpty) {
        _fail('$path.ingredients[$i]', 'a non-empty string', ingredient);
      }
      ingredientNames.add(ingredient.trim());
    }

    return PlannedMeal(
      type: type,
      name: name.trim(),
      calories: _calories(json['calories'], '$path.calories'),
      ingredients: List.unmodifiable(ingredientNames),
    );
  }

  /// Accepts a number, or a string that is clearly one number ("400").
  int _calories(Object? value, String path) {
    final number = switch (value) {
      num n => n,
      String s => num.tryParse(s.trim()),
      _ => null,
    };
    if (number == null || !number.isFinite) _fail(path, 'a number', value);
    return number.round();
  }

  Map<String, dynamic> _map(Object? value, String path) {
    if (value is Map<String, dynamic>) return value;
    _fail(path, 'an object', value);
  }

  List<Object?> _list(Object? value, String path) {
    if (value is List<Object?>) return value;
    _fail(path, 'an array', value);
  }

  Never _fail(String path, String expected, Object? actual) {
    throw InvalidMealPlanFailure(
      '$path: expected $expected, got ${actual ?? 'nothing'}',
    );
  }
}
