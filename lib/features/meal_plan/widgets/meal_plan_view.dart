import 'package:flutter/material.dart';
import 'package:meal_planner/core/theme.dart';
import 'package:meal_planner/features/meal_plan/domain/meal_plan.dart';

/// A generated [MealPlan] broken down by days and meals.
class MealPlanSliver extends StatelessWidget {
  const MealPlanSliver({required this.plan, super.key});

  final MealPlan plan;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: _Summary(plan: plan)),
          SliverList.separated(
            itemCount: plan.days.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, index) => _DaySection(day: plan.days[index]),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.plan});

  final MealPlan plan;

  @override
  Widget build(BuildContext context) {
    final dayCount = plan.days.length;
    final mealsPerDay = dayCount == 0 ? 0 : plan.days.first.meals.length;
    final averageCalories = dayCount == 0 ? 0 : plan.totalCalories ~/ dayCount;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your meal plan',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '$dayCount ${dayCount == 1 ? 'day' : 'days'} · '
            '$mealsPerDay meals/day · ~${_formatKcal(averageCalories)} kcal/day',
            style: const TextStyle(
              color: AppColors.mutedTextColor,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({required this.day});

  final MealPlanDay day;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Day ${day.day}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Text(
              '${_formatKcal(day.totalCalories)} kcal',
              style: const TextStyle(
                color: AppColors.mutedTextColor,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final (index, meal) in day.meals.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          _MealTile(meal: meal),
        ],
      ],
    );
  }
}

class _MealTile extends StatelessWidget {
  const _MealTile({required this.meal});

  final PlannedMeal meal;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE0E0E0)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: AppColors.secondaryColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _iconFor(meal.type),
              size: 18,
              color: AppColors.primaryColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meal.type.label,
                  style: const TextStyle(
                    color: AppColors.mutedTextColor,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meal.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_formatKcal(meal.calories)} kcal',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(MealType type) => switch (type) {
    MealType.breakfast => Icons.free_breakfast_outlined,
    MealType.lunch => Icons.lunch_dining_outlined,
    MealType.dinner => Icons.dinner_dining_outlined,
  };
}

/// Formats calories with a thousands separator, e.g. 1284 → "1,284",
/// matching the calorie figure on Home.
String _formatKcal(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
