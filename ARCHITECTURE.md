# Meal Planner – Architecture (Sprint 2)

Sprint 2 turns the static sprint-1 UI into a data-driven app. Recipes come from a public REST API, favorites are shared between screens and survive a restart, and the data logic is kept apart from the UI.

This document describes the code as it is and explains **why** each decision was made. Slide numbers refer to *Flutter mobilfejlesztés – 2. alkalom*.

---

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
| `ServerFailure` | `badResponse` (e.g. HTTP 500) | We couldn't load the recipes. Please try again later. |
| `ParsingFailure` | unexpected JSON shape | We received unexpected data. Please try again later. |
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
- **No unit tests yet.** The design allows them: the service and repository are plain classes, and every provider can be overridden.
- **TheMealDB has no nutrition data.** Energy shows "Not available", and the macro and servings UI from sprint 1 was replaced with category, cuisine and ingredient count.
- **Pull-to-refresh on web** works with touch, not with a mouse drag (Flutter's default scroll behaviour).
