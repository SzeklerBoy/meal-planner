import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_providers.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

class MealPlanNotifier extends AsyncNotifier<MealPlan?> {
  MealPlanRequest? _lastRequest;

  @override
  FutureOr<MealPlan?> build() => null;

  /// Whether [retry] has a request to repeat
  bool get canRetry => _lastRequest != null;

  /// Generates a plan for [request]
  Future<void> generate(MealPlanRequest request) async {
    if (state.isLoading) return;

    _lastRequest = request;
    // Riverpod keeps the previous plan in `state.value` while loading.
    state = const AsyncLoading();

    final result = await AsyncValue.guard(
      () => ref.read(mealPlanRepositoryProvider).generate(request),
    );
    if (!ref.mounted) return;
    state = result;
  }

  Future<void> retry() async {
    final request = _lastRequest;
    if (request == null) return;
    await generate(request);
  }
}

final mealPlanProvider = AsyncNotifierProvider<MealPlanNotifier, MealPlan?>(
  MealPlanNotifier.new,
  retry: (_, _) => null,
);
