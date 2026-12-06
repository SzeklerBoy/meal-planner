import 'dart:async';

import 'package:dio/dio.dart';
import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/core/network/dio_error_mapper.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_ai_service.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_parser.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_validator.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

class MealPlanRepository {
  MealPlanRepository(
    this._service, {
    MealPlanParser parser = const MealPlanParser(),
    MealPlanValidator validator = const MealPlanValidator(),
    this.timeout = defaultTimeout,
  }) : _parser = parser,
       _validator = validator;

  static const Duration defaultTimeout = Duration(seconds: 20);

  final MealPlanAiService _service;
  final MealPlanParser _parser;
  final MealPlanValidator _validator;
  final Duration timeout;

  Future<MealPlan> generate(MealPlanRequest request) async {
    try {
      final raw = await _service.generate(request).timeout(timeout);
      final plan = _parser.parse(raw);
      _validator.validate(plan, request);
      return plan;
    } on TimeoutException {
      throw const TimeoutFailure();
    } on DioException catch (e) {
      throw mapDioException(e);
    } on Failure {
      rethrow;
    } catch (e) {
      throw UnknownFailure(e);
    }
  }
}
