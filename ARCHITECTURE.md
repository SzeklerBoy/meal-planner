# Meal Planner – Architecture

This document describes the code as it is and explains **why** each decision was made.

- **Sprint 2** (sections 1–5) turns the static sprint-1 UI into a data-driven app. Recipes come from a public REST API, favorites are shared between screens and survive a restart, and the data logic is kept apart from the UI. Slide numbers there refer to *Flutter mobilfejlesztés – 2. alkalom*.
- **Sprint 3** (sections 6–11) adds the AI Meal Plan Generator and the first automated tests. Slide numbers there refer to *Flutter mobilfejlesztés – 3. alkalom*.

---

# Sprint 2 – Recipes and favorites

## 1. Definition of Done

| # | Requirement | Status | Where |
|---|---|---|---|
| 1 | Load recipes from a public API | ✓ | `lib/shared/recipes/data/recipe_api_service.dart`, `recipe_repository.dart` |
| 2 | JSON → `Recipe` model | ✓ | `lib/shared/recipes/data/meal_dto.dart`, `meal_mapper.dart` |
| 3 | Loading state | ✓ | `lib/features/home/home_screen.dart`, `lib/shared/widgets/state_views.dart` |
| 4 | Error state | ✓ | same, with messages from `lib/core/error/failure.dart` |
| 5 | Empty state | ✓ | Home: "No recipes found.", Favorites: "No favorites yet." |
| 6 | Retry | ✓ | Retry button + automatic retry policy in `recipes_provider.dart` |
| 7 | Add / remove favorites | ✓ | `lib/shared/widgets/favorite_button.dart` |
| 8 | Shared favorite state on several screens | ✓ | `lib/shared/favorites/favorites_provider.dart` (Home, Details, Favorites) |
| 9 | Save favorites locally | ✓ | `lib/shared/favorites/favorites_repository.dart` |
| 10 | Favorites survive a restart | ✓ | loaded in `FavoritesNotifier.build()` |
| 11 | UI separated from data handling | ✓ | layers below |
| 12 | Recipe search | – optional, not done | the repository already has `searchRecipes()` |
| 13 | Offline recipe list | – optional, not done | |
| 14 | Cache | – optional, not done | |

---

## 2. Layers and data flow

```
 Recipes                                     Favorites
 ───────                                     ─────────
 TheMealDB REST API                          SharedPreferences (device)
        │  JSON                                     │  List<String>
        ▼                                           ▼
 RecipeApiService      (HTTP, DTOs)          FavoritesRepository  (load / save)
        │  MealsResponseDto                         │  Set<String>
        ▼                                           ▼
 RecipeRepository      (DTO → Recipe,        favoritesProvider    (AsyncNotifier,
        │               errors → Failure)           │              optimistic toggle)
        ▼                                           │
 recipesProvider       (FutureProvider)             │
        │                                           │
        └──────────────┬────────────────────────────┘
                       ▼
        favoriteRecipesProvider / isFavoriteProvider
                       │  AsyncValue / bool
                       ▼
     HomeScreen · RecipeDetailsScreen · FavoritesScreen
```

| Layer | Classes | Responsibility |
|---|---|---|
| Presentation | `HomeScreen`, `RecipeDetailsScreen`, `FavoritesScreen`, `RecipeCard`, `FavoriteButton`, state views | Show the state, react to taps. No HTTP, no JSON, no storage. |
| State management | `recipesProvider`, `favoritesProvider`, `isFavoriteProvider`, `favoriteRecipesProvider` | Current app state as `AsyncValue`s, the single shared favorites state |
| Repository | `RecipeRepository`, `FavoritesRepository` | Give the app domain data (`Recipe`, `Set<String>`), translate technical errors into `Failure`s |
| Data source | `RecipeApiService` + `dioProvider`, `SharedPreferencesAsync` | Talk to the network or the device storage |

**Why:** `HomeScreen` only needs to know "I need the recipes", not where they come from (slides 62, 84). If the API or the storage changes, only the lower layers change. Every arrow points down; no lower layer imports a higher one.

---

## 3. Decisions and why

### 3.1 State management: Riverpod 3
- Favorites are needed on three screens (Home, Details, Favorites). `setState` would mean passing the list through widgets that don't use it (prop drilling, slides 15–16).
- `AsyncValue` models loading, data and error directly. Screens use `.when(...)` instead of their own `isLoading` / `errorMessage` fields (slides 26, 68–69).
- Providers can be overridden in tests (`ProviderScope(overrides: ...)`), so no real server is needed (slide 26).
- The course recommends Riverpod for the Meal Planner, and the later AI sprint can reuse it (slide 30).

Rule used in the widgets: `ref.watch` inside `build` to show state, `ref.read` inside event handlers to call methods (slide 21).

### 3.2 API: TheMealDB with a central Dio client
- TheMealDB is public, needs no API key, and is the API used in the course (slide 58).
- `lib/core/network/api_config.dart` holds the base URL (`https://www.themealdb.com/api/json/v1/1/`) and the 10 s connect and receive timeouts.
- `createDio()` in `lib/core/network/dio_client.dart` builds the only `Dio` instance: base URL, timeouts, `Accept: application/json`, and request logging only in debug builds (slides 59–60).
- **Why a provider and not `static DioClient.instance`:** `dioProvider` keeps the configuration in one place just like the singleton, but tests can replace it with `dioProvider.overrideWithValue(...)`.

Endpoints used: `search.php?s=` (list and search) and `lookup.php?i=` (one recipe).

### 3.3 Data models: DTO vs domain model
- `MealDto` mirrors TheMealDB: the API's field names (`idMeal`, `strMeal`, ...), everything nullable, and the 20 `strIngredientN` / `strMeasureN` pairs collected into one list.
- `Recipe` / `Ingredient` (`lib/shared/recipes/domain/`) are the app's own model. Screens only ever see these.
- `MealDtoMapper.toDomain()` is the only place that knows both.

**Why two models:** if the API is replaced, only the DTO and the mapper change; the screens keep using `Recipe` (slides 72–75). TheMealDB's names (`strMealThumb`) would be hard to read across the UI.

**Missing and invalid data** (slides 76–79):

| Field | Missing → | Reason |
|---|---|---|
| `idMeal` | record rejected (`FormatException`, skipped) | A recipe without an id can't be opened or favorited |
| `strMeal` | `"Unnamed recipe"` | Show something instead of an empty title |
| `strCategory` | `"Other"` | As on slide 78 |
| `strMealThumb` | `null` → placeholder image in `RecipeImage` | |
| calories | `null` → "Not available", never "0 kcal" | TheMealDB has no calories; the field exists for a future API |
| ingredient measure | `null` | |

`MealDto._readString` accepts a string or a number, trims it, and treats empty text as `null`. This is the type check on slide 79. `{"meals": null}` (no results) becomes an empty list, which the UI shows as the Empty state.

`isFavorite` is **not** a field on `Recipe`. Favorites are user state and live in their own provider (slide 81).

### 3.4 Repository pattern
- `RecipeApiService` knows endpoints and parameters and returns DTOs. It only throws technical errors (`DioException`, `FormatException`).
- `RecipeRepository` is what the rest of the app uses: `getRecipes()`, `searchRecipes()`, `getRecipeById()`. It returns `Recipe`s and throws **only** `Failure`s (slides 85–86).
- One bad record is skipped instead of failing the whole list.
- **No separate abstract interface:** a Dart class can be faked with `implements RecipeRepository`, and the provider can be overridden. An extra interface would add files without adding behaviour (slide 98: the goal isn't more classes).
- The Riverpod wiring is in `recipe_providers.dart`, so the service and repository stay plain Dart classes.

### 3.5 Error handling
`Failure` (`lib/core/error/failure.dart`) is a sealed class with a user-friendly `message` (slides 104–105):

| Failure | Cause | Message |
|---|---|---|
| `NetworkFailure` | `DioExceptionType.connectionError` | You're offline. Check your connection and try again. |
| `TimeoutFailure` | connect / send / receive / transform timeout | The server is taking too long. Please try again. |
| `ServerFailure` | `badResponse` (e.g. HTTP 500) | The server couldn't complete the request. Please try again later. |
| `ParsingFailure` | unexpected JSON shape | We received unexpected data. Please try again later. |
| `InvalidMealPlanFailure` | Sprint 3: the generated meal plan failed a check (section 8.4) | We couldn't create a valid meal plan. Please try again. |
| `StorageFailure` | SharedPreferences read or write failed | We couldn't save your favorites. Please try again. |
| `UnknownFailure` | anything else | Something went wrong. Please try again. |

`mapDioException` (`lib/core/network/dio_error_mapper.dart`) does the HTTP part of this mapping. Cancelled requests are not failures: the repository rethrows them so the caller can ignore them (slides 63–65).

The path of an error is **technical error → repository → `Failure` → provider → `failureMessage()` → UI**, so no screen ever handles a `DioException`.

### 3.6 UI states
Home switches on `recipesProvider` (slides 99–103):

| State | UI |
|---|---|
| Loading (first load) | full-area spinner (`LoadingView`) |
| Refresh (pull-to-refresh) | the old list stays visible with the refresh indicator |
| Error | message + Retry (`ErrorView`) |
| Empty | "No recipes found." + Retry |
| Data | list of `RecipeCard`s |

Favorites has its own empty message ("No favorites yet. Tap the heart on a recipe to save it."). An empty list means something different there than on Home (slide 103).

### 3.7 Retry policy
- **Manual:** Retry calls `ref.invalidate(recipesProvider)`. Pull-to-refresh calls `ref.refresh(recipesProvider.future)`.
- **Automatic:** Riverpod 3 retries every failed provider by default, 10 times over about 45 s, with the spinner showing the whole time. `recipesProvider` replaces that with **3 retries after 1 s, 2 s and 4 s**, and only for `NetworkFailure`, `TimeoutFailure` and `ServerFailure`. Parsing errors would just fail again, so they're shown right away.
- **Why it's safe:** loading the list is a GET, so retrying it can't create duplicates (slides 106–109).
- `favoritesProvider` has automatic retry turned off. A local storage error won't fix itself in seconds.

### 3.8 Favorites: one shared state
- `FavoritesNotifier` (`AsyncNotifier<Set<String>>`) is the single in-memory source of truth for every heart (slides 14, 94). It stores ids only.
- `isFavoriteProvider(id)` (a family) lets each heart watch only its own recipe, so toggling one heart rebuilds only that heart.
- `favoriteRecipesProvider` combines the ids with `recipesProvider` to build the Favorites list.
- `FavoriteButton` is the only widget that toggles. It's used on the card (top-right of the image), in the details hero, and on the Favorites screen. The three always agree because they watch the same state.

### 3.9 Persistence: SharedPreferences
- `FavoritesRepository` stores the ids as a string list under the key `favorite_ids` through `SharedPreferencesAsync` (slide 125). On web this is `localStorage`.
- **Why not SQLite:** a small list of ids is exactly what SharedPreferences is for (slides 128, 139). A database would only be worth it for the optional offline recipe cache.
- **State vs storage:** Riverpod holds the current state in memory; SharedPreferences is the persistent source that `build()` loads from at startup (slides 12, 122–123).

### 3.10 Optimistic updates
`FavoritesNotifier.toggle()` (slides 112–118):
1. waits for the initial load if it's still running;
2. sets the new state at once, so the heart changes immediately;
3. saves the **whole** set;
4. if saving fails, restores the previous state (unless a newer toggle already replaced it) and rethrows. `FavoriteButton` then shows a SnackBar.

Favoriting is quick, easy to undo and low-risk, which is the case where the slides recommend an optimistic UI. Because each toggle saves the complete newest set, quick repeated taps end with the correct value stored (slide 114).

---

## 4. Folder structure

```
lib/
  main.dart                              ProviderScope + MaterialApp
  core/                                  app-wide infrastructure, no feature logic
    theme.dart                           AppColors
    error/failure.dart                   sealed Failure hierarchy
    network/api_config.dart              TheMealDB base URL, timeouts
    network/dio_client.dart              createDio(), dioProvider
    network/dio_error_mapper.dart        mapDioException()
  shared/                                used by more than one feature
    recipes/
      domain/recipe.dart                 Recipe
      domain/ingredient.dart             Ingredient
      data/meal_dto.dart                 MealDto (API shape)
      data/meals_response_dto.dart       {"meals": [...]} wrapper
      data/meal_mapper.dart              MealDto.toDomain()
      data/recipe_api_service.dart       HTTP calls
      data/recipe_repository.dart        Recipe access + error mapping
      data/recipe_providers.dart         recipeApiServiceProvider, recipeRepositoryProvider
      providers/recipes_provider.dart    recipesProvider + retry policy
    favorites/
      favorites_repository.dart          SharedPreferences load/save
      favorites_provider.dart            FavoritesNotifier + derived providers
    widgets/
      recipe_card.dart                   card with image, title, heart
      recipe_image.dart                  network image + placeholder
      favorite_button.dart               heart toggle
      state_views.dart                   Loading/Error/Empty views, failureMessage()
  features/                              one folder per screen
    home/home_screen.dart
    recipe_details/recipe_details_screen.dart
    favorites/favorites_screen.dart
    meal_plan/                           Sprint 3, see section 9
test/
  meal_plan/                             Sprint 3, see section 10
```

**Why `shared/`:** recipes are used by Home, Details and Favorites. The favorites state is needed by the shared `RecipeCard`. Putting them inside one feature would force the other features to import it.

**Dependency rules:**
- `features/` may import `shared/` and `core/`. A feature imports another feature only to navigate to its screen (Home → Favorites, Home/Favorites → Details).
- `shared/` imports only `core/`.
- `core/` imports nothing from `shared/` or `features/`.

This is a feature-based layout (slide 95). The slides note it isn't the only correct structure.

---

## 5. Known limitations and next steps
- **Favorites need the recipe list.** The Favorites screen filters the loaded recipes, so without a network it shows the error state even though the ids are stored. The fix is the optional offline cache (DoD 13–14): store favorited recipes in SQLite, or load them by id with `getRecipeById()`.
- **No search UI yet** (DoD 12). `RecipeRepository.searchRecipes()` already accepts a `CancelToken`. The next step is a debounced (~300 ms) search screen that cancels the previous request, to avoid race conditions (slides 116–117).
- **No tests for the recipe and favorites code yet.** Sprint 3 added tests for the Meal Plan Generator only (section 10). The same approach works here: the service and repository are plain classes, and every provider can be overridden.
- **TheMealDB has no nutrition data.** Energy shows "Not available", and the macro and servings UI from sprint 1 was replaced with category, cuisine and ingredient count.
- **Pull-to-refresh on web** works with touch, not with a mouse drag (Flutter's default scroll behaviour).

---

# Sprint 3 – AI Meal Plan Generator

The user picks a diet, the number of days, the meals per day and ingredients to leave out, and the app generates a meal plan. There is no real AI yet: a mock service stands in for "our own backend" and answers in the same structured JSON a real one would. Everything above the service (checking, state, UI) is written as if the answer came from a real AI.

## 6. Definition of Done

| # | Requirement | Status | Where |
|---|---|---|---|
| 1 | New Meal Plan Generator screen | ✓ | `lib/features/meal_plan/meal_plan_screen.dart`, opened from the "Meal Plan" item of the Home bottom bar |
| 2 | Diet: Regular, Vegetarian, Vegan | ✓ | `Diet` in `domain/meal_plan_request.dart`, segmented button on the screen |
| 3 | Days: 1, 3 or 7 · Meals per day: 2 or 3 | ✓ | `PlanLength`, `MealsPerDay` (enums, so no other value can be sent) |
| 4 | Excluded ingredients | ✓ | text field + removable chips, cleaned up by `MealPlanRequest.normalizeIngredient()` |
| 5 | Generate Meal Plan button | ✓ | `_GenerateButton` in `meal_plan_screen.dart` |
| 6 | Models `MealPlan`, `MealPlanDay`, `PlannedMeal` | ✓ | `domain/meal_plan.dart` |
| 7 | Processing the generated JSON | ✓ | `data/meal_plan_parser.dart` (structure) + `data/meal_plan_validator.dart` (rules) |
| 8 | Separate repository and service layer | ✓ | `data/meal_plan_repository.dart`, `data/meal_plan_ai_service.dart` |
| 9 | Mock AI service that uses the preferences | ✓ | `data/mock_meal_plan_ai_service.dart` |
| 10 | Riverpod: Loading, Success, Error | ✓ | `providers/meal_plan_provider.dart` (`AsyncNotifier<MealPlan?>`) |
| 11 | Button disabled while generating | ✓ | `onPressed: null` + spinner, and a guard in the notifier |
| 12 | Result by days and meals | ✓ | `widgets/meal_plan_view.dart` |
| 13 | Checking the result (number of days and meals, …) | ✓ | `MealPlanValidator` |
| 14 | At least two automated tests: structure + error handling | ✓ | `test/meal_plan/` (48 tests, section 10) |
| 15 | Saving generated plans locally | – optional, not done | |
| 16 | Shopping list | – optional, not done | |
| 17 | Real AI through our own backend | – optional, not done | only `MealPlanAiService` would need a new implementation |

---

## 7. Layers and data flow

```
 MealPlanScreen          form fields = local widget state (diet, days, meals, exclusions)
        │  MealPlanRequest                       ▲  AsyncValue<MealPlan?>
        ▼                                        │
 mealPlanProvider        MealPlanNotifier: idle (null) / loading / data / error,
        │                double-tap guard, manual retry only
        ▼
 MealPlanRepository      service → timeout (20 s) → MealPlanParser → MealPlanValidator
        │                throws only Failures
        ▼
 MealPlanAiService       abstract: Future<String> generate(request) → raw JSON text
        ▲
 MockMealPlanAiService   today: hand-written meal pool, 1.5–2.5 s latency, 5% failures
 (a backend client)      later: HTTP call to our own backend, which calls the AI provider
```

| Layer | Classes | Responsibility |
|---|---|---|
| Presentation | `MealPlanScreen`, `MealPlanSliver`, state views from Sprint 2 | The form, the button, the plan. No JSON, no rules. |
| State management | `mealPlanProvider` / `MealPlanNotifier` | The state of the current generation as an `AsyncValue` |
| Repository | `MealPlanRepository`, `MealPlanParser`, `MealPlanValidator` | Turn the backend's answer into a checked `MealPlan`, or a `Failure` |
| Data source | `MealPlanAiService`, `MockMealPlanAiService` | Talk to "the backend" |

**Where a real backend plugs in:** the app should never call an AI provider directly. A second `MealPlanAiService` implementation would send `request.toJson()` to our own backend with Dio, and the backend holds the API key and calls the AI (slides 41–45). `mealPlanAiServiceProvider` is the only line that changes. The parser and validator stay in the app even then: the backend should check the answer too, but the app must not trust it blindly.

---

## 8. Decisions and why

### 8.1 The mock behind an interface
- `MealPlanAiService` is an `abstract interface class`. In Sprint 2 the recipe classes had no interface (section 3.4), but here there really are two implementations: the mock today, a backend client later (slide 45: the app shouldn't depend on which AI provider is used).
- Tests use a third one, `FakeMealPlanAiService` (slides 83–84).
- The service returns the **raw JSON text**, not a `MealPlan`. So the mock's answer goes through the same parsing and checks a real AI answer would (slides 65–66), and a fake can easily return broken JSON.

### 8.2 The request and the JSON shape
The request is sent in the shape of slide 48:

```json
{ "diet": "vegetarian", "days": 3, "meals_per_day": 3, "excluded_ingredients": ["mushrooms"] }
```

The answer follows slide 66, with an `ingredients` list added to every meal, so the diet and the exclusions can be checked:

```json
{ "days": [ { "day": 1, "meals": [
  { "type": "breakfast", "name": "Overnight oats with berries", "calories": 380,
    "ingredients": ["rolled oats", "oat milk", "blueberries"] } ] } ] }
```

2 meals per day means lunch + dinner, 3 means breakfast + lunch + dinner (`MealsPerDay.mealTypes`).

### 8.3 Free-text input and prompt injection
The excluded ingredients come from a free-text field, the kind of input slides 63–64 warn about. `MealPlanRequest` cleans every entry before it leaves the app:
- only letters, spaces, hyphens and apostrophes are kept, then it's trimmed and lowercased
- 2–30 characters, at most 10 entries, no duplicates
- entries that are too long are dropped, not cut, because a shortened name could exclude something else
- the list is always sent as a data field, never mixed into an instruction text

The enums make it impossible to ask for e.g. 365 days (slide 44). This doesn't replace checks on the backend: anything the app checks can be bypassed, so a real backend has to check the same things again.

### 8.4 Checking the answer in three steps
A successful request doesn't mean the plan is usable (slides 54, 68–70). Following the pipeline on slide 72:

| Step | Where | Rejects |
|---|---|---|
| 1. Valid JSON? | `MealPlanParser` | text that isn't JSON, e.g. a cut-off answer |
| 2. Matches the schema? | `MealPlanParser` | not an object, missing `days` / `day` / `meals` / `type` / `name` / `ingredients`, wrong types, an unknown meal type, calories that aren't a number (slide 67) |
| 3. Meets our rules? | `MealPlanValidator` | wrong number of days, days not numbered 1..N, a day without exactly the requested meals, calories outside 1–3000, a meal without ingredients, a meal that doesn't fit the diet, an excluded ingredient |

Every problem becomes an `InvalidMealPlanFailure`. Its `details` say what was wrong (for logs and tests), and the user sees only "We couldn't create a valid meal plan. Please try again." (slide 71).

**Diet and exclusions** (`domain/ingredient_rules.dart`): ingredients are compared by whole words with a rough singular form, so "mushrooms" excludes "mushroom risotto" but "egg" doesn't match "eggplant". A small list of plant-based products ("oat milk", "peanut butter", "coconut milk", …) is accepted as vegan, even though it contains "milk" or "butter".

**The meal name is checked as well,** not just the ingredients. An AI may answer "Chicken salad" and leave the chicken out of the list. The downside is that a name like "Mushroom-free stew" is rejected too, which is acceptable for a safety check.

### 8.5 Repair vs reject
Slide 71 allows repairing a clear format mistake, but not a content mistake:
- **Repaired:** calories sent as a numeric string (`"400"`, `" 520 "`) become a number. The mock sends 10% of calories this way, so this path is used in practice.
- **Rejected:** `"kb. 350"`, a meal with chicken in a vegetarian plan, a missing meal. The app never "fixes" a plan that breaks the user's diet and shows it as valid.

### 8.6 Errors and timeouts
`MealPlanRepository.generate()` follows the Sprint 2 rule: it throws only `Failure`s (section 3.5).
- No answer within **20 s** → `TimeoutFailure`. A generative AI can be slow (slide 51), but the spinner must not run forever (debugging example on slide 89).
- `DioException`s go through the same `mapDioException`, so a real backend client gets the same messages as the recipe API.
- `ServerFailure`'s message was made generic ("The server couldn't complete the request…"), because it's now used for more than recipes.

### 8.7 State: `MealPlanNotifier`
- `AsyncNotifier<MealPlan?>`: `null` means "nothing generated yet", so the screen can tell the first visit apart from an empty result.
- **Double-tap guard:** `generate()` returns at once if a generation is running. Disabling the button already prevents this in the UI, and the guard protects against a second call slipping through before the button rebuilds (slide 52: we don't want two paid AI requests).
- **No automatic retry** (`retry: (_, _) => null`). The recipe list retries automatically because a GET is cheap and safe (section 3.7). An AI generation costs money on every attempt (slides 53, 71), so it's only repeated when the user taps Retry. `retry()` sends the last request again.
- **The previous plan stays visible while regenerating:** Riverpod keeps the old value in the loading state, and the screen shows it with a thin progress bar instead of replacing it with a spinner.
- The provider isn't auto-disposed, so the last plan is still there when the user leaves the screen and comes back. It's in memory only (section 11).

### 8.8 The screen
- **The form fields are local widget state** (`ConsumerStatefulWidget`). They're only input for the next request; nothing else in the app needs them. Only the generation, which is async and has loading and error states, lives in Riverpod. This is the same `setState` vs Riverpod split as in Sprint 2 (section 3.1).
- **States:**

| State | UI |
|---|---|
| Idle (nothing generated) | "Choose your preferences and tap Generate." |
| Loading (first time) | Generate disabled with a spinner and "Generating…", form disabled, `LoadingView` below |
| Loading (regenerating) | the same button, the previous plan with a progress bar above it |
| Error | `ErrorView` with the `Failure`'s message and Retry |
| Data | a summary line, then one section per day with its calorie total and a tile per meal |

- The plan is a lazy `SliverList` with one item per day, so a 7-day plan doesn't build all 21 tiles at once (slide 101).
- Only the "Meal Plan" item of the Home bottom bar leads anywhere. The other items stay inert.

### 8.9 The mock AI service
- A hand-written pool of 36 meals: 12 per meal type, of which 4 are vegan, 4 vegetarian and 4 with meat or fish. Each meal knows the strictest diet it fits and its ingredients.
- It picks meals that fit the diet and the exclusions, and avoids repeating a meal while the pool allows it.
- If the exclusions leave no meal for a slot, it ignores them. The validator then rejects the plan, so the user sees an error instead of a plan with an excluded ingredient.
- **Latency:** 1.5–2.5 s, so the loading state can be seen (slide 51).
- **5% failures on purpose,** so the error state and Retry can be shown in a demo, and so every check is used on real mock output. One of:
  - HTTP 503 from "the backend"
  - JSON cut in half
  - an extra day
  - a broken rule: an excluded ingredient added, a meat dish in a vegetarian or vegan plan, or a missing meal
- `failureRate`, `random`, `minLatency` and `maxLatency` are constructor parameters, so tests can turn the failures and the waiting off and use a fixed seed.

---

## 9. Folder structure (Sprint 3)

```
lib/features/meal_plan/                  only this screen uses it, so it's a feature, not shared/
  domain/
    meal_plan.dart                       MealPlan, MealPlanDay, PlannedMeal, MealType
    meal_plan_request.dart               Diet, PlanLength, MealsPerDay, MealPlanRequest + input clean-up
    ingredient_rules.dart                diet and exclusion matching, shared by the mock and the validator
  data/
    meal_plan_ai_service.dart            abstract MealPlanAiService
    mock_meal_plan_ai_service.dart       MockMealPlanAiService + the meal pool
    meal_plan_parser.dart                steps 1–2: JSON + schema, calorie repair
    meal_plan_validator.dart             step 3: our rules
    meal_plan_repository.dart            service → timeout → parse → validate, Failures only
    meal_plan_providers.dart             mealPlanAiServiceProvider, mealPlanRepositoryProvider
  providers/meal_plan_provider.dart      MealPlanNotifier, mealPlanProvider
  widgets/meal_plan_view.dart            MealPlanSliver: summary, days, meal tiles
  meal_plan_screen.dart                  MealPlanScreen: form + result
test/meal_plan/
  helpers/fake_meal_plan_ai_service.dart FakeMealPlanAiService
  helpers/meal_plan_fixtures.dart        requests, a valid plan as JSON, Dio errors
  meal_plan_structure_test.dart
  meal_plan_error_handling_test.dart
  meal_plan_provider_test.dart
  meal_plan_screen_test.dart
```

The dependency rules of section 4 still hold: `meal_plan` imports `core/` and `shared/widgets/state_views.dart`, and Home imports `MealPlanScreen` only to navigate to it.

---

## 10. Tests

Run with `flutter test`. 48 tests, all deterministic: no network, no real waiting, and the mock always uses a fixed seed.

| File | Type | What it checks | Slide 88 item |
|---|---|---|---|
| `meal_plan_structure_test.dart` | unit | the real mock + repository for every combination of 1/3/7 days × 2/3 meals: exact number of days, numbering, exact meals and meal types per day, daily totals; vegetarian and vegan plans contain no meat or animal products; excluded ingredients never appear; `"400"` is repaired to `400`; every one of the mock's simulated failures is rejected; too many exclusions give an error, not a crash | response structure, number of days, number of meals |
| `meal_plan_error_handling_test.dart` | unit | the real repository with a fake backend: HTTP 503 → `ServerFailure`, no connection → `NetworkFailure`, no answer → `TimeoutFailure`, an unexpected exception → `UnknownFailure`; broken JSON, a missing field, `"kb. 350"`, the wrong number of days, a missing meal, days out of order, chicken in a vegetarian plan, feta in a vegan plan, an excluded ingredient → `InvalidMealPlanFailure`; plant-based milk and butter pass as vegan | error handling |
| `meal_plan_provider_test.dart` | unit (Riverpod) | starts with no plan; success → data; error → `AsyncError`, then `retry()` recovers with the same request; a second `generate()` while loading is ignored; no automatic retry; the previous plan stays while regenerating; `retry()` without a request does nothing | loading state, error handling |
| `meal_plan_screen_test.dart` | widget | the idle hint; Generate disabled with a spinner while generating and a second tap ignored; the plan shown by days and meals; the error message with Retry, and Retry loading the plan; an excluded ingredient cleaned up into a chip and sent with the request | loading state, error handling |

**How:**
- **Fakes, not mocks** (slides 83–84): `FakeMealPlanAiService` is a small working implementation whose answer each test chooses: fixed JSON, an error, or a `Completer` the test completes later. It also counts the calls, which is all the "how was it called" checking these tests need. No mocking package was needed.
- Only the service is replaced. The real repository, parser, validator, notifier and screen run in every test, overridden through `mealPlanAiServiceProvider` with `ProviderContainer.test` or `ProviderScope`.
- **Content isn't compared word for word** (slide 87): two generations may pick different meals and both be fine. The tests check the shape and the rules, never which meals were chosen.
- The diet test uses its own list of forbidden words, not `IngredientRules`, so it doesn't just repeat the code it checks.
- The "plant-based milk passes" case guards against the opposite mistake: without it, a validator that rejects everything would pass every other test.
- Arrange – Act – Assert is marked in the longer tests (slide 85).

---

## 11. Known limitations and next steps (Sprint 3)
- **The mock isn't AI.** 36 meals, so a 7-day plan repeats meals, especially with a strict diet and exclusions. A real backend would replace only the service.
- **No backend,** so authentication, rate limiting and cost control (slides 44, 53) aren't covered. In a real app they have to be enforced on the backend; the app can't be trusted to limit itself.
- **Too many exclusions end in an error** ("We couldn't create a valid meal plan…") instead of an explanation of which exclusion left nothing to pick.
- **Plans aren't saved** (optional item). The last plan stays in memory until the app is closed. Saving it would be a `MealPlanRepository` + SharedPreferences or SQLite job, like favorites (section 3.9), with `toJson` on the models.
- **The name check is strict:** "Mushroom-free stew" is rejected when mushrooms are excluded (section 8.4).
- **Planned meals aren't recipes,** so they can't open the recipe details screen. The optional shopping list would need quantities per ingredient, which the plan doesn't have yet.
- **No integration test** (slide 79) for the whole Home → Meal Plan → Generate flow yet.
