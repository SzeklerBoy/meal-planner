import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_ai_service.dart';
import 'package:meal_planner/features/meal_plan/domain/ingredient_rules.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

/// Simulates the AI meal plan backend without any network or API key.
class MockMealPlanAiService implements MealPlanAiService {
  MockMealPlanAiService({
    this.failureRate = 0.05,
    Random? random,
    this.minLatency = const Duration(milliseconds: 1500),
    this.maxLatency = const Duration(milliseconds: 2500),
  }) : assert(failureRate >= 0 && failureRate <= 1),
       assert(minLatency <= maxLatency),
       _random = random ?? Random();

  final double failureRate;
  final Duration minLatency;
  final Duration maxLatency;
  final Random _random;

  static const double _caloriesAsStringRate = 0.1;

  @override
  Future<String> generate(MealPlanRequest request) async {
    await Future<void>.delayed(_latency());

    final days = _buildDays(request);
    if (_random.nextDouble() < failureRate) {
      return _simulateFailure(request, days);
    }
    return jsonEncode({'days': days});
  }

  Duration _latency() {
    final spread = maxLatency.inMilliseconds - minLatency.inMilliseconds;
    final extra = spread > 0 ? _random.nextInt(spread + 1) : 0;
    return minLatency + Duration(milliseconds: extra);
  }

  List<Map<String, dynamic>> _buildDays(MealPlanRequest request) {
    final used = <String>{};
    return [
      for (var day = 1; day <= request.length.days; day++)
        {
          'day': day,
          'meals': [
            for (final type in request.mealsPerDay.mealTypes)
              _toJson(_pick(type, request, used)),
          ],
        },
    ];
  }

  /// Picks a meal for one slot, avoiding repeats while the pool allows it.
  _MockMeal _pick(MealType type, MealPlanRequest request, Set<String> used) {
    final suitable = _pool
        .where((meal) => meal.type == type && meal.suits(request.diet))
        .toList();
    var allowed = suitable
        .where((meal) => !meal.contains(request.excludedIngredients))
        .toList();
    // Nothing left: ignore the exclusions (see the class comment).
    if (allowed.isEmpty) allowed = suitable;

    final fresh = allowed.where((meal) => !used.contains(meal.name)).toList();
    final candidates = fresh.isNotEmpty ? fresh : allowed;
    final meal = candidates[_random.nextInt(candidates.length)];
    used.add(meal.name);
    return meal;
  }

  Map<String, dynamic> _toJson(_MockMeal meal) => {
    'type': meal.type.jsonValue,
    'name': meal.name,
    'calories': _random.nextDouble() < _caloriesAsStringRate
        ? '${meal.calories}'
        : meal.calories,
    'ingredients': meal.ingredients,
  };

  String _simulateFailure(
    MealPlanRequest request,
    List<Map<String, dynamic>> days,
  ) {
    final kind = _SimulatedFailure
        .values[_random.nextInt(_SimulatedFailure.values.length)];
    switch (kind) {
      case _SimulatedFailure.serverError:
        final options = RequestOptions(path: '/meal-plans');
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: options, statusCode: 503),
          message: 'Simulated AI backend error',
        );
      case _SimulatedFailure.malformedJson:
        final json = jsonEncode({'days': days});
        return json.substring(0, json.length ~/ 2);
      case _SimulatedFailure.extraDay:
        days.add({'day': days.length + 1, 'meals': days.last['meals']});
        return jsonEncode({'days': days});
      case _SimulatedFailure.ruleViolation:
        final meals = (days.first['meals'] as List)
            .cast<Map<String, dynamic>>();
        _breakRule(request, meals);
        return jsonEncode({'days': days});
    }
  }

  void _breakRule(MealPlanRequest request, List<Map<String, dynamic>> meals) {
    final first = meals.first;
    if (request.excludedIngredients.isNotEmpty) {
      final excluded = request.excludedIngredients.first;
      first['name'] = '${first['name']} with $excluded';
      first['ingredients'] = [...first['ingredients'] as List, excluded];
    } else if (request.diet != Diet.regular) {
      final type = MealType.tryParse(first['type'] as String);
      final meat = _pool.firstWhere(
        (meal) => meal.type == type && !meal.suits(Diet.vegetarian),
      );
      meals[0] = _toJson(meat);
    } else {
      meals.removeLast();
    }
  }
}

enum _SimulatedFailure { serverError, malformedJson, extraDay, ruleViolation }

/// One entry of the hand-written meal pool.
class _MockMeal {
  const _MockMeal(
    this.name,
    this.type,
    this.calories,
    this.strictestDiet,
    this.ingredients,
  );

  final String name;
  final MealType type;
  final int calories;

  /// The strictest diet this meal fits: a vegan meal also fits vegetarian
  /// and regular, a vegetarian one also fits regular.
  final Diet strictestDiet;
  final List<String> ingredients;

  bool suits(Diet diet) => strictestDiet.index >= diet.index;

  /// Checks the name as well, like the validator does.
  bool contains(List<String> excluded) => [
    name,
    ...ingredients,
  ].any((text) => IngredientRules.excludedMatch(text, excluded) != null);
}

/// 12 meals per meal type: 4 vegan, 4 vegetarian, 4 with meat or fish.
const List<_MockMeal> _pool = [
  // Breakfast
  _MockMeal(
    'Overnight oats with berries',
    MealType.breakfast,
    380,
    Diet.vegan,
    ['rolled oats', 'oat milk', 'blueberries', 'chia seeds', 'maple syrup'],
  ),
  _MockMeal(
    'Avocado toast with cherry tomatoes',
    MealType.breakfast,
    360,
    Diet.vegan,
    ['wholegrain bread', 'avocado', 'cherry tomatoes', 'lemon juice'],
  ),
  _MockMeal('Tofu scramble with spinach', MealType.breakfast, 320, Diet.vegan, [
    'tofu',
    'spinach',
    'onion',
    'turmeric',
    'olive oil',
  ]),
  _MockMeal(
    'Peanut butter banana smoothie bowl',
    MealType.breakfast,
    410,
    Diet.vegan,
    ['banana', 'peanut butter', 'soy milk', 'rolled oats'],
  ),
  _MockMeal(
    'Greek yogurt with granola and honey',
    MealType.breakfast,
    350,
    Diet.vegetarian,
    ['greek yogurt', 'granola', 'honey', 'strawberries'],
  ),
  _MockMeal(
    'Spinach and feta omelette',
    MealType.breakfast,
    340,
    Diet.vegetarian,
    ['eggs', 'spinach', 'feta', 'butter'],
  ),
  _MockMeal(
    'Pancakes with maple syrup',
    MealType.breakfast,
    450,
    Diet.vegetarian,
    ['flour', 'milk', 'eggs', 'maple syrup', 'butter'],
  ),
  _MockMeal(
    'Mushroom and cheese toast',
    MealType.breakfast,
    380,
    Diet.vegetarian,
    ['wholegrain bread', 'mushrooms', 'cheddar'],
  ),
  _MockMeal('Bacon and eggs on toast', MealType.breakfast, 480, Diet.regular, [
    'bacon',
    'eggs',
    'wholegrain bread',
    'cherry tomatoes',
  ]),
  _MockMeal('Ham and cheese croissant', MealType.breakfast, 420, Diet.regular, [
    'croissant',
    'ham',
    'cheese',
  ]),
  _MockMeal('Smoked salmon bagel', MealType.breakfast, 430, Diet.regular, [
    'bagel',
    'smoked salmon',
    'cream cheese',
    'capers',
  ]),
  _MockMeal(
    'Turkey sausage breakfast wrap',
    MealType.breakfast,
    460,
    Diet.regular,
    ['tortilla', 'turkey sausage', 'eggs', 'bell pepper'],
  ),

  // Lunch
  _MockMeal('Chickpea quinoa salad', MealType.lunch, 480, Diet.vegan, [
    'quinoa',
    'chickpeas',
    'cucumber',
    'cherry tomatoes',
    'olive oil',
  ]),
  _MockMeal('Red lentil soup', MealType.lunch, 420, Diet.vegan, [
    'red lentils',
    'carrots',
    'onion',
    'garlic',
    'cumin',
  ]),
  _MockMeal('Falafel wrap with hummus', MealType.lunch, 540, Diet.vegan, [
    'falafel',
    'tortilla',
    'hummus',
    'lettuce',
    'tomato',
  ]),
  _MockMeal(
    'Tofu vegetable stir-fry with rice',
    MealType.lunch,
    510,
    Diet.vegan,
    ['rice', 'tofu', 'broccoli', 'bell pepper', 'soy sauce'],
  ),
  _MockMeal('Caprese sandwich', MealType.lunch, 520, Diet.vegetarian, [
    'ciabatta',
    'mozzarella',
    'tomato',
    'basil',
  ]),
  _MockMeal('Mushroom risotto', MealType.lunch, 560, Diet.vegetarian, [
    'arborio rice',
    'mushrooms',
    'parmesan',
    'vegetable stock',
    'butter',
  ]),
  _MockMeal(
    'Halloumi and roasted vegetable salad',
    MealType.lunch,
    490,
    Diet.vegetarian,
    ['halloumi', 'zucchini', 'bell pepper', 'rocket', 'olive oil'],
  ),
  _MockMeal(
    'Spinach and ricotta quiche',
    MealType.lunch,
    530,
    Diet.vegetarian,
    ['eggs', 'ricotta', 'spinach', 'shortcrust pastry'],
  ),
  _MockMeal('Grilled chicken caesar salad', MealType.lunch, 520, Diet.regular, [
    'chicken breast',
    'romaine lettuce',
    'parmesan',
    'croutons',
  ]),
  _MockMeal('Tuna salad sandwich', MealType.lunch, 480, Diet.regular, [
    'tuna',
    'wholegrain bread',
    'mayonnaise',
    'lettuce',
  ]),
  _MockMeal('Beef burrito bowl', MealType.lunch, 620, Diet.regular, [
    'ground beef',
    'rice',
    'black beans',
    'corn',
    'salsa',
  ]),
  _MockMeal('Chicken noodle soup', MealType.lunch, 450, Diet.regular, [
    'chicken thigh',
    'egg noodles',
    'carrots',
    'celery',
  ]),

  // Dinner
  _MockMeal('Chickpea and spinach curry', MealType.dinner, 580, Diet.vegan, [
    'chickpeas',
    'spinach',
    'coconut milk',
    'tomato',
    'rice',
  ]),
  _MockMeal(
    'Spaghetti with tomato and basil',
    MealType.dinner,
    540,
    Diet.vegan,
    ['spaghetti', 'tomato', 'garlic', 'basil', 'olive oil'],
  ),
  _MockMeal('Black bean tacos', MealType.dinner, 560, Diet.vegan, [
    'black beans',
    'corn tortillas',
    'avocado',
    'salsa',
    'red onion',
  ]),
  _MockMeal('Lentil stuffed bell peppers', MealType.dinner, 500, Diet.vegan, [
    'bell pepper',
    'rice',
    'lentils',
    'tomato',
    'onion',
  ]),
  _MockMeal('Vegetable lasagne', MealType.dinner, 640, Diet.vegetarian, [
    'lasagne sheets',
    'zucchini',
    'ricotta',
    'mozzarella',
    'tomato sauce',
  ]),
  _MockMeal('Mushroom stroganoff', MealType.dinner, 590, Diet.vegetarian, [
    'mushrooms',
    'sour cream',
    'onion',
    'egg noodles',
  ]),
  _MockMeal('Paneer tikka masala', MealType.dinner, 650, Diet.vegetarian, [
    'paneer',
    'tomato',
    'cream',
    'rice',
    'garam masala',
  ]),
  _MockMeal('Margherita pizza', MealType.dinner, 700, Diet.vegetarian, [
    'pizza dough',
    'mozzarella',
    'tomato sauce',
    'basil',
  ]),
  _MockMeal(
    'Salmon with roasted potatoes',
    MealType.dinner,
    610,
    Diet.regular,
    ['salmon fillet', 'potatoes', 'broccoli', 'lemon'],
  ),
  _MockMeal('Spaghetti bolognese', MealType.dinner, 680, Diet.regular, [
    'spaghetti',
    'ground beef',
    'tomato sauce',
    'onion',
    'parmesan',
  ]),
  _MockMeal('Chicken stir-fry', MealType.dinner, 590, Diet.regular, [
    'chicken breast',
    'broccoli',
    'bell pepper',
    'soy sauce',
    'rice',
  ]),
  _MockMeal(
    'Pork chops with mashed potatoes',
    MealType.dinner,
    720,
    Diet.regular,
    ['pork chops', 'potatoes', 'butter', 'milk', 'green beans'],
  ),
];
