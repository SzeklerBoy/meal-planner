import 'dart:async';

import 'package:meal_planner/features/meal_plan/data/meal_plan_ai_service.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

/// A hand-written fake of the AI backend (slides 83–84).
///
/// Each test decides what the "backend" answers, so tests never depend on
/// the mock's randomness or latency. [callCount] and [lastRequest] show how
/// it was called.
class FakeMealPlanAiService implements MealPlanAiService {
  /// [respond] gets the request and the 1-based number of the call, so a
  /// test can e.g. fail the first call and succeed on the retry.
  FakeMealPlanAiService(this._respond);

  /// Always answers with [json].
  FakeMealPlanAiService.returns(String json) : _respond = ((_, _) async => json);

  /// Always throws [error], like a failing backend.
  FakeMealPlanAiService.throws(Object error)
    : _respond = ((_, _) => Future<String>.error(error));

  /// Answers only when the test completes [completer].
  FakeMealPlanAiService.pending(Completer<String> completer)
    : _respond = ((_, _) => completer.future);

  final Future<String> Function(MealPlanRequest request, int call) _respond;

  int callCount = 0;
  MealPlanRequest? lastRequest;

  @override
  Future<String> generate(MealPlanRequest request) {
    callCount++;
    lastRequest = request;
    return _respond(request, callCount);
  }
}
