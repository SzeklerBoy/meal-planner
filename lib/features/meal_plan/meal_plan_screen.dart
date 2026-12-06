import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meal_planner/core/theme.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';
import 'package:meal_planner/features/meal_plan/providers/meal_plan_provider.dart';
import 'package:meal_planner/features/meal_plan/widgets/meal_plan_view.dart';
import 'package:meal_planner/shared/widgets/state_views.dart';

/// Meal Plan Generator: preferences form on top, the generated plan below.
class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});

  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanScreenState();
}

class _MealPlanScreenState extends ConsumerState<MealPlanScreen> {
  Diet _diet = Diet.regular;
  PlanLength _length = PlanLength.threeDays;
  MealsPerDay _mealsPerDay = MealsPerDay.three;
  final List<String> _excluded = [];
  final TextEditingController _excludeController = TextEditingController();
  String? _excludeError;

  bool get _excludedFull =>
      _excluded.length >= MealPlanRequest.maxExcludedIngredients;

  @override
  void dispose() {
    _excludeController.dispose();
    super.dispose();
  }

  /// Adds the text field's content as an excluded ingredient.
  ///
  /// Returns `false` if the text was not usable, so [_generate] does not
  /// silently drop something the user typed but did not add.
  bool _addExcluded() {
    final raw = _excludeController.text;
    if (raw.trim().isEmpty) return true;

    final normalized = MealPlanRequest.normalizeIngredient(raw);
    if (normalized == null) {
      setState(() => _excludeError = 'Use 2–30 letters.');
      return false;
    }
    setState(() {
      if (!_excluded.contains(normalized) && !_excludedFull) {
        _excluded.add(normalized);
      }
      _excludeController.clear();
      _excludeError = null;
    });
    return true;
  }

  void _removeExcluded(String ingredient) {
    setState(() => _excluded.remove(ingredient));
  }

  void _generate() {
    if (!_addExcluded()) return;
    FocusScope.of(context).unfocus();
    ref
        .read(mealPlanProvider.notifier)
        .generate(
          MealPlanRequest(
            diet: _diet,
            length: _length,
            mealsPerDay: _mealsPerDay,
            excludedIngredients: _excluded,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final planAsync = ref.watch(mealPlanProvider);
    final isLoading = planAsync.isLoading;

    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundColor,
        surfaceTintColor: AppColors.backgroundColor,
        title: const Text(
          'Meal Plan Generator',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
            sliver: SliverToBoxAdapter(child: _buildForm(isLoading)),
          ),
          ..._buildResult(planAsync),
        ],
      ),
    );
  }

  Widget _buildForm(bool isLoading) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Diet'),
        SegmentedButton<Diet>(
          showSelectedIcon: false,
          segments: [
            for (final diet in Diet.values)
              ButtonSegment(value: diet, label: Text(diet.label)),
          ],
          selected: {_diet},
          onSelectionChanged: isLoading
              ? null
              : (selection) => setState(() => _diet = selection.first),
        ),
        const _SectionLabel('Days'),
        SegmentedButton<PlanLength>(
          showSelectedIcon: false,
          segments: [
            for (final length in PlanLength.values)
              ButtonSegment(value: length, label: Text('${length.days}')),
          ],
          selected: {_length},
          onSelectionChanged: isLoading
              ? null
              : (selection) => setState(() => _length = selection.first),
        ),
        const _SectionLabel('Meals per day'),
        SegmentedButton<MealsPerDay>(
          showSelectedIcon: false,
          segments: [
            for (final meals in MealsPerDay.values)
              ButtonSegment(value: meals, label: Text('${meals.count}')),
          ],
          selected: {_mealsPerDay},
          onSelectionChanged: isLoading
              ? null
              : (selection) => setState(() => _mealsPerDay = selection.first),
        ),
        const _SectionLabel('Excluded ingredients'),
        _buildExcludedField(isLoading),
        if (_excluded.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ingredient in _excluded)
                InputChip(
                  label: Text(ingredient),
                  isEnabled: !isLoading,
                  onDeleted: () => _removeExcluded(ingredient),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _GenerateButton(isLoading: isLoading, onPressed: _generate),
      ],
    );
  }

  Widget _buildExcludedField(bool isLoading) {
    final enabled = !isLoading && !_excludedFull;
    return TextField(
      controller: _excludeController,
      enabled: enabled,
      maxLength: MealPlanRequest.maxIngredientLength,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _addExcluded(),
      onChanged: (_) {
        if (_excludeError != null) setState(() => _excludeError = null);
      },
      decoration: InputDecoration(
        hintText: 'e.g. mushrooms',
        isDense: true,
        border: const OutlineInputBorder(),
        errorText: _excludeError,
        helperText: _excludedFull
            ? 'Up to ${MealPlanRequest.maxExcludedIngredients} ingredients.'
            : null,
        suffixIcon: IconButton(
          tooltip: 'Add ingredient',
          icon: const Icon(Icons.add),
          onPressed: enabled ? _addExcluded : null,
        ),
      ),
    );
  }

  /// The result area below the form, one entry per state.
  List<Widget> _buildResult(AsyncValue<MealPlan?> planAsync) {
    final plan = planAsync.value;

    if (planAsync.isLoading) {
      if (plan == null) return [_fill(const LoadingView())];
      // Regenerating: keep the previous plan visible.
      return [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
          sliver: SliverToBoxAdapter(
            child: LinearProgressIndicator(color: AppColors.primaryColor),
          ),
        ),
        MealPlanSliver(plan: plan),
      ];
    }

    if (planAsync.hasError) {
      return [
        _fill(
          ErrorView(
            message: failureMessage(planAsync.error!),
            onRetry: () => ref.read(mealPlanProvider.notifier).retry(),
          ),
        ),
      ];
    }

    if (plan == null) {
      return [
        _fill(
          const EmptyView(
            icon: Icons.restaurant_menu,
            message: 'Choose your preferences and tap Generate.',
          ),
        ),
      ];
    }

    return [MealPlanSliver(plan: plan)];
  }

  static Widget _fill(Widget child) {
    return SliverFillRemaining(hasScrollBody: false, child: child);
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Disabled with a spinner while generating, so the user can't start a
/// second request and can see that something is happening (slides 51–52).
class _GenerateButton extends StatelessWidget {
  const _GenerateButton({required this.isLoading, required this.onPressed});

  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryColor,
          foregroundColor: AppColors.backgroundColor,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        child: isLoading
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Generating…'),
                ],
              )
            : const Text('Generate Meal Plan'),
      ),
    );
  }
}
