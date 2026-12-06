import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_providers.dart';
import 'package:meal_planner/features/meal_plan/providers/meal_plan_provider.dart';

import 'helpers/fake_meal_plan_ai_service.dart';
import 'helpers/meal_plan_fixtures.dart';

/// The Riverpod state of the generator: idle → loading → data / error,
/// manual retry only, and no second request while one is running.
///
/// Only the AI service is replaced; the real repository, parser and
/// validator run behind the notifier.
void main() {
  ProviderContainer containerWith(FakeMealPlanAiService fake) {
    return ProviderContainer.test(
      overrides: [mealPlanAiServiceProvider.overrideWithValue(fake)],
    );
  }

  test('starts with no plan', () {
    final container = containerWith(
      FakeMealPlanAiService.returns(validPlanJson()),
    );

    final state = container.read(mealPlanProvider);
    expect(state.isLoading, isFalse);
    expect(state.hasError, isFalse);
    expect(state.value, isNull);
  });

  test('a successful generation ends in AsyncData with the plan', () async {
    final container = containerWith(
      FakeMealPlanAiService.returns(validPlanJson()),
    );

    await container.read(mealPlanProvider.notifier).generate(request());

    final state = container.read(mealPlanProvider);
    expect(state.hasValue, isTrue);
    expect(state.value!.days, hasLength(3));
  });

  test('an error ends in AsyncError, and retry() recovers', () async {
    // Arrange: the first call fails, the second succeeds.
    final fake = FakeMealPlanAiService(
      (_, call) async => call == 1 ? throw serverError() : validPlanJson(),
    );
    final container = containerWith(fake);
    final notifier = container.read(mealPlanProvider.notifier);
    final req = request();

    // Act + Assert: error
    await notifier.generate(req);
    final failed = container.read(mealPlanProvider);
    expect(failed.hasError, isTrue);
    expect(failed.error, isA<ServerFailure>());

    // Act + Assert: retry sends the same request again
    await notifier.retry();
    final recovered = container.read(mealPlanProvider);
    expect(recovered.hasError, isFalse);
    expect(recovered.value!.days, hasLength(3));
    expect(fake.callCount, 2);
    expect(fake.lastRequest, same(req));
  });

  test('a second generate() while loading is ignored', () async {
    final completer = Completer<String>();
    final fake = FakeMealPlanAiService.pending(completer);
    final container = containerWith(fake);
    final notifier = container.read(mealPlanProvider.notifier);

    final first = notifier.generate(request());
    final second = notifier.generate(request());

    expect(container.read(mealPlanProvider).isLoading, isTrue);
    expect(fake.callCount, 1);

    completer.complete(validPlanJson());
    await Future.wait([first, second]);
    expect(container.read(mealPlanProvider).hasValue, isTrue);
  });

  test('a failed generation is not retried automatically', () async {
    // Each generation would be a paid AI request (slides 52, 71).
    final fake = FakeMealPlanAiService.throws(serverError());
    final container = containerWith(fake);

    await container.read(mealPlanProvider.notifier).generate(request());
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(container.read(mealPlanProvider).hasError, isTrue);
    expect(fake.callCount, 1);
  });

  test('the previous plan stays available while regenerating', () async {
    final second = Completer<String>();
    final fake = FakeMealPlanAiService(
      (_, call) => call == 1 ? Future.value(validPlanJson()) : second.future,
    );
    final container = containerWith(fake);
    final notifier = container.read(mealPlanProvider.notifier);

    await notifier.generate(request());
    final firstPlan = container.read(mealPlanProvider).value;

    final regenerating = notifier.generate(request());
    final state = container.read(mealPlanProvider);
    expect(state.isLoading, isTrue);
    expect(state.value, same(firstPlan));

    second.complete(validPlanJson());
    await regenerating;
  });

  test('retry() without an earlier request does nothing', () async {
    final fake = FakeMealPlanAiService.returns(validPlanJson());
    final container = containerWith(fake);

    await container.read(mealPlanProvider.notifier).retry();

    expect(fake.callCount, 0);
    expect(container.read(mealPlanProvider).value, isNull);
  });
}
