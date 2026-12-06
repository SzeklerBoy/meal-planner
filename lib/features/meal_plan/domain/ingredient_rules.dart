import 'package:meal_planner/features/meal_plan/domain/meal_plan_request.dart';

/// Food rules shared by the mock AI service and the business validation.
abstract final class IngredientRules {
  /// Whether [ingredient] contains [term] as a word or a phrase,
  /// e.g. `matches('smoked salmon', 'salmon')` is `true`.
  static bool matches(String ingredient, String term) {
    final words = _words(ingredient);
    final termWords = _words(term);
    if (termWords.isEmpty || termWords.length > words.length) return false;

    for (var start = 0; start + termWords.length <= words.length; start++) {
      var found = true;
      for (var i = 0; i < termWords.length; i++) {
        if (words[start + i] != termWords[i]) {
          found = false;
          break;
        }
      }
      if (found) return true;
    }
    return false;
  }

  /// The first of [excluded] that [ingredient] contains, or `null`.
  static String? excludedMatch(String ingredient, Iterable<String> excluded) {
    for (final term in excluded) {
      if (matches(ingredient, term)) return term;
    }
    return null;
  }

  /// Why [ingredient] does not fit [diet], or `null` if it fits.
  static String? dietViolation(String ingredient, Diet diet) {
    if (diet == Diet.regular) return null;
    if (_plantBased.any((term) => matches(ingredient, term))) return null;

    if (_meatAndFish.any((term) => matches(ingredient, term))) {
      return 'meat or fish';
    }
    if (diet == Diet.vegan) {
      if (_dairy.any((term) => matches(ingredient, term))) return 'dairy';
      if (_eggs.any((term) => matches(ingredient, term))) return 'eggs';
      if (_honey.any((term) => matches(ingredient, term))) return 'honey';
    }
    return null;
  }

  /// Plant-based products whose name contains an animal keyword
  static const List<String> _plantBased = [
    'peanut butter',
    'almond butter',
    'cashew butter',
    'coconut milk',
    'oat milk',
    'soy milk',
    'almond milk',
    'rice milk',
    'coconut cream',
    'coconut yogurt',
    'soy yogurt',
    'vegan cheese',
    'vegan butter',
  ];

  static const List<String> _meatAndFish = [
    'meat',
    'chicken',
    'beef',
    'pork',
    'bacon',
    'ham',
    'turkey',
    'lamb',
    'veal',
    'duck',
    'steak',
    'sausage',
    'salami',
    'pepperoni',
    'prosciutto',
    'chorizo',
    'gelatin',
    'fish',
    'salmon',
    'tuna',
    'cod',
    'anchovy',
    'sardine',
    'shrimp',
    'prawn',
    'crab',
    'lobster',
  ];

  static const List<String> _dairy = [
    'milk',
    'cheese',
    'butter',
    'cream',
    'yogurt',
    'yoghurt',
    'ghee',
    'feta',
    'mozzarella',
    'parmesan',
    'cheddar',
    'ricotta',
    'halloumi',
    'paneer',
    'mascarpone',
  ];

  static const List<String> _eggs = ['egg', 'mayonnaise'];

  static const List<String> _honey = ['honey'];

  static final RegExp _separator = RegExp(r"[^\p{L}']+", unicode: true);

  static List<String> _words(String text) => text
      .toLowerCase()
      .split(_separator)
      .where((word) => word.isNotEmpty)
      .map(_singular)
      .toList();

  /// A rough singular form. It only has to be consistent, because both
  /// sides of a comparison go through it.
  static String _singular(String word) {
    if (word.length > 4 && word.endsWith('ies')) {
      return '${word.substring(0, word.length - 3)}y';
    }
    if (word.length > 3 && word.endsWith('oes')) {
      return word.substring(0, word.length - 2);
    }
    if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) {
      return word.substring(0, word.length - 1);
    }
    return word;
  }
}
