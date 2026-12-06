import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_repository.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

import 'helpers/fake_meal_plan_ai_service.dart';
import 'helpers/meal_plan_fixtures.dart';

/// Error handling of the meal plan pipeline (slides 54, 66–72, 88).
///
/// A fake backend gives a controlled answer, and the real repository,
/// parser and validator must turn every bad answer into the right [Failure]:
/// technical errors (network, HTTP, timeout) as well as content errors
/// (broken JSON, wrong structure, rule violations).
void main() {
  /// Runs the real repository against a fake that answers with [json].
  Future<void> generateFrom(String json, [MealPlanRequest? req]) {
    return MealPlanRepository(
      FakeMealPlanAiService.returns(json),
    ).generate(req ?? request());
  }

  final invalidPlan = throwsA(isA<InvalidMealPlanFailure>());

  group('technical errors', () {
    test('HTTP 503 from the backend → ServerFailure', () {
      final repository = MealPlanRepository(
        FakeMealPlanAiService.throws(serverError(503)),
      );

      expect(
        repository.generate(request()),
        throwsA(
          isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 503),
        ),
      );
    });

    test('no connection → NetworkFailure', () {
      final repository = MealPlanRepository(
        FakeMealPlanAiService.throws(connectionError()),
      );

      expect(repository.generate(request()), throwsA(isA<NetworkFailure>()));
    });

    test('unexpected exception → UnknownFailure', () {
      final repository = MealPlanRepository(
        FakeMealPlanAiService.throws(StateError('boom')),
      );

      expect(repository.generate(request()), throwsA(isA<UnknownFailure>()));
    });

    test('backend never answers → TimeoutFailure', () {
      final repository = MealPlanRepository(
        FakeMealPlanAiService.pending(Completer<String>()),
        timeout: const Duration(milliseconds: 50),
      );

      expect(repository.generate(request()), throwsA(isA<TimeoutFailure>()));
    });
  });

  group('structural validation', () {
    test('not valid JSON', () {
      expect(generateFrom('{"days": [ {"day": 1,'), invalidPlan);
    });

    test('JSON, but not an object', () {
      expect(generateFrom('[]'), invalidPlan);
    });

    test('a meal without a name', () {
      final json = validPlanMap();
      mealsOf(json, 2)[1].remove('name');

      expect(generateFrom(jsonEncode(json)), invalidPlan);
    });

    test('calories as text that is not a number ("kb. 350")', () {
      final json = validPlanMap();
      mealsOf(json, 1)[0]['calories'] = 'kb. 350';

      expect(generateFrom(jsonEncode(json)), invalidPlan);
    });
  });

  group('business validation', () {
    test('wrong number of days (1 instead of 3)', () {
      expect(generateFrom(validPlanJson(days: 1)), invalidPlan);
    });

    test('a day with a missing meal', () {
      final json = validPlanMap();
      mealsOf(json, 1).removeLast();

      expect(generateFrom(jsonEncode(json)), invalidPlan);
    });

    test('days out of order', () {
      final json = validPlanMap();
      final days = json['days'] as List;
      (days[1] as Map<String, dynamic>)['day'] = 3;
      (days[2] as Map<String, dynamic>)['day'] = 2;

      expect(generateFrom(jsonEncode(json)), invalidPlan);
    });

    test('chicken in a vegetarian plan', () {
      final json = validPlanMap();
      mealsOf(json, 1)[1]
        ..['name'] = 'Chicken salad'
        ..['ingredients'] = ['chicken breast', 'lettuce'];

      expect(
        generateFrom(jsonEncode(json), request(diet: Diet.vegetarian)),
        invalidPlan,
      );
    });

    test('feta in a vegan plan', () {
      final json = validPlanMap();
      mealsOf(json, 3)[2]['ingredients'] = ['feta', 'tomato', 'rice'];

      expect(
        generateFrom(jsonEncode(json), request(diet: Diet.vegan)),
        invalidPlan,
      );
    });

    test('an excluded ingredient', () {
      final json = validPlanMap();
      mealsOf(json, 2)[0]
        ..['name'] = 'Mushroom omelette'
        ..['ingredients'] = ['mushrooms', 'tofu'];

      expect(
        generateFrom(jsonEncode(json), request(excluded: ['mushrooms'])),
        invalidPlan,
      );
    });

    test('plant-based "milk" and "butter" are accepted as vegan', () async {
      // Guards against false alarms: without this, a validator that rejects
      // everything would pass every test above.
      final json = validPlanMap();
      mealsOf(json, 1)[0]['ingredients'] = ['oat milk', 'peanut butter'];
      mealsOf(json, 2)[2]['ingredients'] = ['coconut milk', 'chickpeas'];

      await expectLater(
        generateFrom(jsonEncode(json), request(diet: Diet.vegan)),
        completes,
      );
    });
  });

  test('the user sees a friendly message, not the technical details', () {
    const failure = InvalidMealPlanFailure('days: expected 3 days, got 1');

    expect(
      failure.message,
      "We couldn't create a valid meal plan. Please try again.",
    );
  });
}
