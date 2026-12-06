import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/core/error/failure.dart';
import 'package:meal_planner/features/meal_plan/data/meal_plan_providers.dart';
import 'package:meal_planner/features/meal_plan/meal_plan_screen.dart';

import 'helpers/fake_meal_plan_ai_service.dart';
import 'helpers/meal_plan_fixtures.dart';

/// Widget tests of the Meal Plan Generator screen (slides 78, 82, 88):
/// the Generate button's loading state, the result by days, and the error
/// state with Retry. The AI service is a fake; everything above it is real.
void main() {
  Future<void> pumpScreen(WidgetTester tester, FakeMealPlanAiService fake) {
    // Tall enough that all three days are built without scrolling.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    return tester.pumpWidget(
      ProviderScope(
        overrides: [mealPlanAiServiceProvider.overrideWithValue(fake)],
        child: const MaterialApp(home: MealPlanScreen()),
      ),
    );
  }

  Finder buttonWith(String label) {
    return find.ancestor(
      of: find.text(label),
      matching: find.byType(ElevatedButton),
    );
  }

  bool isEnabled(WidgetTester tester, Finder button) {
    return tester.widget<ElevatedButton>(button).onPressed != null;
  }

  testWidgets('shows a hint and an enabled Generate button at first', (
    tester,
  ) async {
    await pumpScreen(tester, FakeMealPlanAiService.returns(validPlanJson()));

    expect(find.text('Choose your preferences and tap Generate.'), findsOne);
    expect(isEnabled(tester, buttonWith('Generate Meal Plan')), isTrue);
  });

  testWidgets('Generate is disabled with a spinner while generating', (
    tester,
  ) async {
    // Arrange
    final completer = Completer<String>();
    final fake = FakeMealPlanAiService.pending(completer);
    await pumpScreen(tester, fake);

    // Act
    await tester.tap(buttonWith('Generate Meal Plan'));
    await tester.pump();

    // Assert
    final button = buttonWith('Generating…');
    expect(button, findsOne);
    expect(isEnabled(tester, button), isFalse);
    expect(
      find.descendant(
        of: button,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOne,
    );

    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    expect(fake.callCount, 1);

    // Let the pending request finish so no timer is left running.
    completer.complete(validPlanJson());
    await tester.pumpAndSettle();
  });

  testWidgets('shows the plan by days and meals when it arrives', (
    tester,
  ) async {
    final completer = Completer<String>();
    await pumpScreen(tester, FakeMealPlanAiService.pending(completer));

    await tester.tap(buttonWith('Generate Meal Plan'));
    await tester.pump();
    completer.complete(validPlanJson());
    await tester.pumpAndSettle();

    expect(find.text('Day 1'), findsOne);
    expect(find.text('Day 2'), findsOne);
    expect(find.text('Day 3'), findsOne);
    expect(find.text('Oat porridge'), findsNWidgets(3));
    expect(find.text('Bean chili'), findsNWidgets(3));
    expect(find.text('Generating…'), findsNothing);
    expect(isEnabled(tester, buttonWith('Generate Meal Plan')), isTrue);
  });

  testWidgets('shows the error with Retry, and Retry loads the plan', (
    tester,
  ) async {
    final fake = FakeMealPlanAiService(
      (_, call) async => call == 1 ? throw serverError() : validPlanJson(),
    );
    await pumpScreen(tester, fake);

    await tester.tap(buttonWith('Generate Meal Plan'));
    await tester.pumpAndSettle();

    expect(find.text(const ServerFailure().message), findsOne);
    expect(find.text('Retry'), findsOne);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Day 1'), findsOne);
    expect(find.text('Retry'), findsNothing);
    expect(fake.callCount, 2);
  });

  testWidgets('an excluded ingredient is cleaned up and sent', (tester) async {
    final fake = FakeMealPlanAiService.returns(validPlanJson());
    await pumpScreen(tester, fake);

    await tester.enterText(find.byType(TextField), ' Mushrooms ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.widgetWithText(InputChip, 'mushrooms'), findsOne);

    await tester.tap(buttonWith('Generate Meal Plan'));
    await tester.pumpAndSettle();

    expect(fake.lastRequest!.excludedIngredients, ['mushrooms']);
  });
}
