import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_parser.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_repository.dart';
import 'package:meal_planner/features/meal_plan/data/mock_meal_plan_ai_service.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

import 'helpers/meal_plan_fixtures.dart';

/// Structure of a generated plan (slide 88: response structure, number of
/// days, number of meals).
///
/// The AI answer is not deterministic (slide 87), so these tests never check
/// which meals were picked, only that the plan has the requested shape and
/// follows the rules. The real mock runs without latency, never fails on
/// purpose and uses a fixed seed, so every run gives the same result.
void main() {
  MealPlanRepository repositoryWithMock({
    int seed = 42,
    double failureRate = 0,
  }) {
    return MealPlanRepository(
      MockMealPlanAiService(
        failureRate: failureRate,
        random: Random(seed),
        minLatency: Duration.zero,
        maxLatency: Duration.zero,
      ),
    );
  }

  /// Every word of a meal's name and ingredients, lowercased.
  Set<String> wordsOf(PlannedMeal meal) {
    return [meal.name, ...meal.ingredients]
        .expand((text) => text.toLowerCase().split(RegExp(r'[^a-z]+')))
        .where((word) => word.isNotEmpty)
        .toSet();
  }

  group('generated plan has the requested shape', () {
    for (final length in PlanLength.values) {
      for (final mealsPerDay in MealsPerDay.values) {
        test('${length.days} days × ${mealsPerDay.count} meals', () async {
          // Arrange
          final repository = repositoryWithMock();
          final req = request(
            diet: Diet.regular,
            length: length,
            meals: mealsPerDay,
          );

          // Act
          final plan = await repository.generate(req);

          // Assert
          expect(plan.days, hasLength(length.days));
          expect(
            plan.days.map((day) => day.day),
            List.generate(length.days, (i) => i + 1),
          );
          for (final day in plan.days) {
            expect(day.meals, hasLength(mealsPerDay.count));
            expect(
              day.meals.map((meal) => meal.type),
              unorderedEquals(mealsPerDay.mealTypes),
            );
            expect(day.meals.every((meal) => meal.calories > 0), isTrue);
            expect(
              day.totalCalories,
              day.meals.fold<int>(0, (sum, meal) => sum + meal.calories),
            );
          }
        });
      }
    }
  });

  group('the mock respects the diet', () {
    const meatAndFish = {
      'chicken',
      'beef',
      'bacon',
      'ham',
      'salmon',
      'tuna',
      'pork',
      'turkey',
    };
    const animalProducts = {
      'feta',
      'mozzarella',
      'egg',
      'eggs',
      'honey',
      'cheddar',
      'yogurt',
    };

    for (final seed in [1, 2, 3, 4, 5]) {
      test('vegetarian plan has no meat or fish (seed $seed)', () async {
        final plan = await repositoryWithMock(seed: seed).generate(
          request(diet: Diet.vegetarian, length: PlanLength.sevenDays),
        );

        for (final meal in plan.days.expand((day) => day.meals)) {
          expect(
            wordsOf(meal).intersection(meatAndFish),
            isEmpty,
            reason: meal.name,
          );
        }
      });

      test('vegan plan has no animal products (seed $seed)', () async {
        final plan = await repositoryWithMock(
          seed: seed,
        ).generate(request(diet: Diet.vegan, length: PlanLength.sevenDays));

        for (final meal in plan.days.expand((day) => day.meals)) {
          expect(
            wordsOf(meal).intersection({...meatAndFish, ...animalProducts}),
            isEmpty,
            reason: meal.name,
          );
        }
      });
    }
  });

  test('the mock leaves out excluded ingredients', () async {
    // The vegetarian pool has several mushroom meals, so this exclusion
    // really changes what the mock may pick.
    for (final seed in [1, 2, 3, 4, 5]) {
      final plan = await repositoryWithMock(seed: seed).generate(
        request(
          diet: Diet.vegetarian,
          length: PlanLength.sevenDays,
          excluded: ['Mushrooms'],
        ),
      );

      for (final meal in plan.days.expand((day) => day.meals)) {
        final text = [meal.name, ...meal.ingredients].join(' ').toLowerCase();
        expect(text, isNot(contains('mushroom')), reason: meal.name);
      }
    }
  });

  test('calories sent as a numeric string are repaired to a number', () {
    // Arrange
    final json = validPlanMap();
    mealsOf(json, 1)[0]['calories'] = '400';
    mealsOf(json, 1)[1]['calories'] = ' 520 ';

    // Act
    final plan = const MealPlanParser().parse(jsonEncode(json));

    // Assert
    expect(plan.days.first.meals[0].calories, 400);
    expect(plan.days.first.meals[1].calories, 520);
  });

  test('every simulated mock failure is rejected, never shown as a plan', () {
    for (var seed = 0; seed < 40; seed++) {
      final req = request(
        diet: Diet.values[seed % Diet.values.length],
        excluded: seed.isEven ? const [] : ['rice'],
      );
      expect(
        repositoryWithMock(seed: seed, failureRate: 1).generate(req),
        throwsA(isA<Failure>()),
        reason: 'seed $seed',
      );
    }
  });

  test('too many exclusions give an error instead of a crash', () {
    // Every vegan breakfast in the pool contains one of these, so the mock
    // has to fall back to a meal the validator rejects.
    final req = request(
      length: PlanLength.oneDay,
      excluded: ['oats', 'avocado', 'tofu', 'banana'],
    );

    expect(
      repositoryWithMock().generate(req),
      throwsA(isA<InvalidMealPlanFailure>()),
    );
  });
}
