# Phase 4 Plan — Library Interface, Search, Filtering and Sorting

> Status: Proposed plan — pending approval. Implementation has not started.
>
> Revision 2: corrected folder availability to three-state semantics and
> bounded, single-flight folder checks.
>
> Scope: Replace the Phase 3 Anime management list with a responsive poster
> library, instant title search, category/watch-status/favourite/no-episode/
> missing-folder filters, sorting with persisted preference, result counts,
> desktop hover interactions, and the approved relocation of the full branding
> logo from Home to Settings. Phase 5+ features remain out of scope.

## 1. Reconnaissance findings

### 1.1 Git state

- Branch: `Working`
- HEAD: `ab5fa09` — `feat: implement Phase 3 anime registration and management`
- `origin/Working` points at the same commit; local is 0 commits ahead and
  0 behind.
- Working tree is clean: no modified or untracked files before this plan.
- The latest commit contains the complete Phase 3 implementation, including
  `test/features/anime_form/anime_management_flow_test.dart`. There is no
  tracked `test/integration/anime_management_flow_test.dart`; the previously
  reported rejected path is stale and requires no action.
- `git diff --check` is clean.

### 1.2 Existing stack and architecture

- Flutter 3.50.3 / Dart 3.14.3, Windows desktop only.
- `material_ui` Material 3, `flutter_riverpod` 3.5, `go_router` 18.2,
  `window_manager` 0.7, Drift 2.36 with `sqlite3` native assets, `path`,
  `win32` + `ffi` for the native folder/image picker.
- One shared `AppDatabase` provider with background SQLite connection;
  repositories are exposed through Riverpod providers; UI never talks to
  Drift directly.
- `AppBootstrap` resolves storage, initializes the database, and currently
  loads only the initial theme mode before the shell is shown.
- `StatefulShellRoute.indexedStack` hosts Home, Anime
  (`/anime`, `/anime/new`, `/anime/:animeId/edit`), and Settings.

### 1.3 Data available for the library

`anime` records expose:

- `id`, `title`, `folder_path`, `thumbnail_path` (relative to `userdata/`)
- `description`, `episode_current`, `episode_total`
- `watch_status` (`none`, `watching`, `completed`, `dropped`)
- `is_favorite`
- `video_count` (nullable; `NULL` means never scanned, `0` means a scan found no
  videos), `last_scanned_at`
- `created_at`, `updated_at` (UTC in SQLite)

Important data limitations for Phase 4:

- Phase 3 never runs a video scan, so normal records have
  `video_count = NULL`. The “No episodes” badge/filter is implemented against
  `video_count == 0`, but it will only match records that were manually seeded
  or will be populated when Phase 5 scanning exists. The UI must explain this
  rather than implying that every unscanned record has episodes.
- Folder existence is not stored in the database. It can be checked read-only
  against `folder_path`; this is not a video scan. Phase 4 uses three states:
  `exists`, `missing` (only from a completed, definitive check), and `unknown`
  (unchecked, permission/IO error, timeout, or an incomplete check). Re-linking
  remains Phase 5.
- Episode-count sorting can use `episode_total` (the user-entered official
  count). It must not depend on `video_count`.

### 1.4 Current Anime page and repository behavior

- `LibraryPage` is the Phase 3 management list: Add anime FAB, list rows with
  title/folder/status/favourite, Edit and Delete actions, empty/error/loading
  states, and `animeListProvider` (`watchAllAnime()`).
- `AnimeRepository.watchAllAnime()` streams `AnimeRecord` ordered by `id`.
  There is no category-aware stream; categories are loaded per record through
  `getCategoriesForAnime()`.
- Existing behavior to preserve:
  - “Your library is empty” empty-state title and both add buttons.
  - Add/Edit routes and save/return behavior.
  - Delete confirmation wording, DB-first deletion, and managed-poster cleanup.
  - Readable repository errors with retry; raw Drift/SQLite errors are never
    shown.
  - Original anime folders and files are never modified.

### 1.5 Settings and theme infrastructure

- `SettingsRepository` is a string key/value store. Its existing keys are
  `theme_mode` and `storage_fallback_notice_dismissed`; the specification
  reserves `library_sort` and `library_sort_desc` for this phase.
- `ThemeModeController` reads its initial value from `AppBootstrap` and
  optimistically updates + persists changes. A sort controller can follow the
  same pattern.
- `AppTheme` provides AMOLED dark and Porcelain light schemes. `Card` uses a
  16 px radius and `outlineVariant` border. `AppWarningColors` is the existing
  theme extension for the orange “Folder missing” state; the red “No episodes”
  state can use `colorScheme.error` / `errorContainer`.
- The specification calls for poster cards with a 2:3 ratio, a bottom title
  gradient, hover scale, and a missing-poster placeholder with the first
  letter of the title.

### 1.6 Current branding

- `HomePage` currently shows `AppFullLogo()` (default width 220) at the top,
  followed by the empty-state content.
- `SettingsPage` has no logo; its scroll view starts with the optional AppData
  fallback notice, then Appearance and Categories.
- `AppShell` uses `AppBrandMark` (32 px icon collapsed; icon + text expanded).
  This is correct and stays unchanged.
- Existing assets: `assets/branding/anime_library_icon.png` (512×512) and
  `assets/branding/anime_library_logo.png` (760×570). The logo SVG uses a
  380×285 viewBox with a 16 px Japanese subtitle; at 220 px rendered width the
  subtitle is only about 9 px and is hard to read. Raising the rendered width
  to 280 px gives roughly 11.8 px, while preserving the 4:3 aspect ratio.
- The original SVGs in `docs/` are tracked and must remain unchanged.

### 1.7 Existing tests and impact

There are 118 passing tests. Phase 4 will change the Anime page and move the
full logo, so the following expectations must be updated while preserving
behavioral coverage:

- `test/features/library/library_page_test.dart` currently asserts list rows,
  row edit/delete keys, and `animeListProvider`. It will be rewritten around
  poster cards and the new providers while retaining empty, add, edit, delete,
  delete-failure, loading, and stream-error scenarios.
- `test/features/shell/app_brand_test.dart` currently expects `AppFullLogo` in
  the shell/Home. It must assert that Home no longer contains it and Settings
  does.
- `test/features/shell/app_shell_test.dart` expects “Your library is empty” and
  stays valid.
- `test/features/settings/settings_page_test.dart` should continue to pass;
  the added logo only changes scroll layout. The 1280×900 test viewport can
  accommodate the larger logo without breaking category interactions.
- The form, repository, service, storage, theme, and startup tests are not
  expected to change except for added repository/settings coverage.

## 2. Proposed user experience

### 2.1 Anime page layout

```text
Anime
┌──────────────────────────────────────────────────────────────┐
│ [ Search anime…                        ] [Sort ▾] [Filters] │
│ 42 of 318 anime                         [Refresh folders]   │
│ [Action ×] [Watching ×] [Favourites ×] [Clear all]          │
│                                                              │
│  ┌───────┐  ┌───────┐  ┌───────┐  ┌───────┐                 │
│  │poster │  │poster │  │poster │  │poster │   responsive 2:3│
│  │ title │  │ title │  │ title │  │ title │   poster grid    │
│  └───────┘  └───────┘  └───────┘  └───────┘                 │
│                                                              │
│                                              [Add anime] FAB │
└──────────────────────────────────────────────────────────────┘
```

- App bar title stays `Anime`.
- Keep the extended `Add anime` FAB and the empty-state add button.
- Toolbar order: search field, sort menu, Filters button, result count, and a
  small refresh action for folder availability. The toolbar uses a `Wrap` so it
  remains usable at the minimum window size (900 px) with an extended rail.
- Result count reads `"<visible> of <total> anime"` (for example
  `42 of 318 anime`) and updates immediately with search/filter changes.
- Active filters appear as removable chips below the toolbar, with a
  `Clear all` action. Search is cleared by the search field’s clear icon; the
  no-results state offers a single action that clears both search and filters.

### 2.2 Poster grid and cards

- Use a lazy `GridView.builder` with
  `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190,
  crossAxisSpacing: 16, mainAxisSpacing: 20, childAspectRatio: 2 / 3)`.
  Cards are therefore approximately 174–190 px wide and exactly 2:3, matching
  the specification’s “about 170 px” guidance and reflowing automatically.
- Grid padding is roughly 20 px horizontally and 96 px at the bottom so the FAB
  never covers the last row.
- Each card is a single 2:3 poster surface with a rounded 14 px clip:
  - Poster: `Image.file(..., fit: BoxFit.cover, cacheWidth: 400,
    filterQuality: FilterQuality.medium, gaplessPlayback: true)` with an
    `errorBuilder`.
  - Missing poster path, unreadable file, or decode failure: a tonal
    placeholder using `primaryContainer`/`secondaryContainer` with a centered
    movie icon and the first character of the title (runes, so emoji do not
    crash). No file-system existence check is needed for rendering.
  - Bottom overlay: transparent-to-dark gradient with the title in white,
    maximum two lines, ellipsis, and a small metadata row.
  - Favourite indicator: top-left star on a translucent tonal chip; tooltip
    “Favourite”.
  - Watch status: small colored dot plus tooltip for Watching / Completed /
    Dropped; no dot for None. The dot is supplementary; the title/dot tooltip
    carries the meaning.
  - “No episodes” chip: red `errorContainer` chip, only when
    `videoCount == 0`; tooltip explains that the last scan found no video
    files.
  - “Folder missing” chip: `AppWarningColors.warningContainer` chip only when
    a completed folder probe definitively returned `missing`; tooltip includes
    the folder path. `exists`, `unknown`, and not-yet-checked paths show no
    chip.
  - The chips are text labels, not color-only indicators.
- Interactions:
  - Hover/focus: subtle scale to 1.03 over 120 ms, elevated outline, and
    stronger action-button opacity. Keep animation lightweight and avoid
    layout changes.
  - Click/tap the card opens the existing Edit form. The Phase 5 detail page
    will replace this behavior later.
  - An always-available small overflow menu (or hover/focus-revealed menu that
    remains keyboard-focusable) provides `Edit` and `Delete`. Delete reuses the
    existing confirmation dialog and `AnimeManagementService`.
  - Right-click is a possible future enhancement; it is not required in
    Phase 4.
  - Card semantics combine title, favourite, watch status, and warning badges;
    buttons have tooltips and keyboard focus.
- The grid uses the existing `StoragePaths.thumbnailFilePath()` result, guarded
  with try/catch, so a malformed legacy path falls back to the placeholder
  instead of throwing.

### 2.3 Search

- `SearchBar`/rounded search field at the top, hint `Search anime`, with a
  clear button when non-empty.
- Instant filtering on every change; no debounce is needed for the 100–500
  record target.
- Case-insensitive substring match on the title only, after trimming the
  query. The title is compared with Dart `toLowerCase()`; this handles the
  expected Latin/Japanese titles better than SQLite’s ASCII-only `NOCASE`.
- Search does not match folder paths or descriptions in Phase 4.
- `Ctrl+F` and other global shortcuts remain Phase 10 polish and are excluded.

### 2.4 Filters

The Filters button opens a desktop-friendly modal dialog (maximum width about
560 px, 28 px radius) rather than a mobile bottom sheet. Filtering applies
immediately; the dialog has `Done` and `Clear all` actions.

Sections:

1. **Categories**
   - Multi-select `FilterChip`s in category sort order.
   - `Any` / `All` `SegmentedButton` controls whether an anime must match at
     least one selected category or every selected category.
   - If no categories exist, show a short “No categories yet” hint; no category
     creation is added here.
   - If a selected category is deleted in Settings, the filter ignores that
     missing ID (it does not hide the entire library), and its chip disappears
     on the next category stream update.
2. **Watch status**
   - Multi-select chips for None, Watching, Completed, Dropped. Multiple
     statuses are ORed.
3. **Quick filters**
   - `Favourites only` switch.
   - `No episodes only` switch with helper text: “Only anime with a completed
     scan can match. Scanning arrives in Phase 5.”
   - `Folder missing only` switch. It matches only `missing`; `unknown` and
     unchecked paths never match. It is disabled with “Checking folders…” only
     until the first completed check. During later refreshes, the last
     completed snapshot remains usable and the dialog shows a small checking
     indicator. If the completed batch contains unknowns, show “Some folders
     could not be checked.”
4. **Clear all**
   - Clears categories, statuses, and quick filters, but not the title search
     unless invoked from the no-results empty state.

Composition rules:

- Search, category, status, favourite, no-episode, and missing-folder
  constraints are combined with AND.
- Within categories, `Any` or `All` controls matching; within watch statuses,
  selected values are ORed.
- No selected categories/statuses means no constraint from that group.
- The Filters button displays a count of active filter groups (not individual
  chips) and an active dot when any filter is applied.
- Active filter chips below the toolbar mirror the dialog and can be removed
  individually.

### 2.5 Sorting

Sort menu options:

| Option | Display label | Order |
|---|---|---|
| `titleAsc` | Title A–Z | Case-insensitive title ascending |
| `titleDesc` | Title Z–A | Case-insensitive title descending |
| `recentlyAdded` | Recently added | `created_at` descending, `id` descending |
| `recentlyEdited` | Recently edited | `updated_at` descending, `id` descending |
| `episodeCount` | Episode count | `episode_total` descending, nulls last, then title A–Z |

- Ties use `id` ascending for deterministic results, except recently-added/
  edited which already use `id` descending.
- Episode-count sorting uses the user-entered total, not `video_count`, because
  scanning is Phase 5.
- The selected sort is applied immediately and persisted through
  `SettingsRepository`; persistence failure reverts the visible selection and
  shows the repository’s friendly message.
- Sorting is applied after search and filters, in memory. No SQL
  `ORDER BY` changes are required beyond the stable repository order.

### 2.6 States and feedback

- **Loading**: a static poster-shaped skeleton grid (about 12 tonal cards) and
  a disabled toolbar. No infinite animations or timers.
- **Empty library**: preserve `Your library is empty` and the add action.
- **No search/filter results**:
  - Search present: “No anime match your search” with “Try a different title or
    clear your filters.”
  - Filters only: “No anime match these filters”.
  - Action: `Clear search and filters`, which resets search + filters but keeps
    the library data.
- **Error**: existing readable message + `Try again`, unwrapping
  `ProviderException`/`RepositoryException` as today.
- **Folder availability**: three-state and independent of the grid. A missing
  badge or missing-filter match requires a completed probe that definitively
  returned `missing`. Permission denied, I/O errors, timeouts, cancellation,
  and paths not yet checked are `unknown`: no badge and no missing-filter
  match. The grid never waits for folder checks; it uses the last completed
  snapshot. If a batch finishes with unknowns, show a subtle caption/count and
  allow refresh.
- Delete failures keep the card/record/poster intact and show the existing
  friendly message; delete success removes the card through the Drift stream
  and shows `Anime removed from library.`.

## 3. Data, repository, and provider design

### 3.1 Category-aware repository stream

Add to `AnimeRepository` (without changing existing methods):

```dart
class AnimeLibraryEntry {
  const AnimeLibraryEntry({required this.anime, required this.categoryIds});

  final AnimeRecord anime;
  final Set<int> categoryIds;
}

Stream<List<AnimeLibraryEntry>> watchLibraryEntries();
```

Implementation:

- Start from `select(animeTable)` with a `leftOuterJoin` to
  `animeCategoryTable` on `anime_id`.
- Order by `anime.id` ascending for stable input ordering.
- Use `query.watch()` so changes to both `anime` and `anime_category` notify
  the library.
- Group rows by anime ID into `AnimeLibraryEntry`, collecting category IDs.
- Wrap stream errors in `PersistenceException('Could not load anime records.')`
  and rethrow existing `RepositoryException`s, matching `watchAllAnime()`.
- Keep `watchAllAnime()`, `getAllAnime()`, CRUD, duplicate-folder, and
  transactional save methods unchanged.

This is one query, no N+1 category lookups, and no schema change.

### 3.2 Pure filtering/sorting layer

Create `lib/features/library/library_models.dart` and
`lib/features/library/library_query.dart` (names may be adjusted during
implementation):

- `enum LibrarySortOption { titleAsc, titleDesc, recentlyAdded,
  recentlyEdited, episodeCount }`
- `enum CategoryMatchMode { any, all }`
- `class LibraryFilterState` with query, selected category IDs, category match
  mode, selected watch statuses, favourites-only, no-episodes-only,
  missing-folder-only; immutable `copyWith`, `clearGroup`, and active-filter
  helpers.
- `class LibraryView { final List<AnimeLibraryEntry> visible; final int total; }`
- `LibraryView buildLibraryView({...})` containing all search/filter/sort logic
  as a pure function. This is the primary unit-test surface and avoids widget
  tests for combinatorial logic.

Normalization details:

- Search: trim, lowercase, substring on title.
- Category IDs: intersect with currently existing category IDs before matching
  so a deleted category does not hide everything.
- Missing folder: `availability[normalizedFolderPath] ==
  FolderAvailability.missing`; `exists`, `unknown`, and unchecked paths do not
  match.
- No episodes: `anime.videoCount == 0`; `NULL` and other values do not match.
- Title comparison: lowercase, then original title, then id, for stable
  tie-breaking.

### 3.3 Riverpod providers

Replace the Phase 3 `animeListProvider` with focused providers:

- `libraryEntriesProvider = StreamProvider<List<AnimeLibraryEntry>>` wrapping
  `watchLibraryEntries()`.
- `libraryFilterControllerProvider =
  NotifierProvider<LibraryFilterController, LibraryFilterState>` containing
  setters for query, category toggles/match mode, status toggles, quick
  filters, and clear actions.
- `libraryCategoriesProvider = StreamProvider<List<Category>>` wrapping
  `categoryRepository.watchCategories()` for the filter dialog. (The existing
  Settings counts provider remains untouched.)
- `librarySortControllerProvider =
  NotifierProvider<LibrarySortController, LibrarySortOption>` loading the
  initial sort from `AppBootstrap` and persisting changes through
  `SettingsRepository`.
- `folderStatusServiceProvider = Provider<FolderStatusService>` — injectable
  filesystem probe, overridden with a fake in widget tests.
- `folderAvailabilityProvider =
  NotifierProvider<FolderAvailabilityController, FolderAvailabilityState>`.
  The state holds `Map<String, FolderAvailability> byPath`, `isChecking`,
  `hasCompletedCheck`, and `unknownCount`. It retains the last completed
  snapshot during a refresh and never throws into the page. The controller
  listens to entry changes without resetting the snapshot, exposes `refresh()`,
  runs only one batch at a time, and coalesces requests made while a batch is
  running into one follow-up.
- `libraryView` can be computed directly in `LibraryPage` from the above
  providers using the pure function, or exposed as a derived `Provider` if that
  keeps the page readable.

No filter/search state is persisted. Only the sort preference is persisted, as
required.

### 3.4 Sort persistence

Extend `SettingKeys` and `SettingsRepository`:

- `library_sort` values: `title`, `recently_added`, `recently_edited`,
  `episode_count`.
- `library_sort_desc` values: `1` / `0`.
- `getLibrarySort()` parses both keys; unknown/invalid values fall back to
  `titleAsc` without throwing.
- `setLibrarySort(option)` writes both keys atomically in one Drift transaction,
  wrapped in the existing repository error handling.

Extend `AppBootstrap` with `initialLibrarySort` loaded at startup (alongside
`initialThemeMode`) so the first grid render already uses the saved order and
there is no sort flash. `LibrarySortController` follows the existing
`ThemeModeController` pattern: optimistic state update, persist, and revert on
failure.

Mapping:

| Option | `library_sort` | `library_sort_desc` |
|---|---|---|
| Title A–Z | `title` | `0` |
| Title Z–A | `title` | `1` |
| Recently added | `recently_added` | `1` |
| Recently edited | `recently_edited` | `1` |
| Episode count | `episode_count` | `1` |

### 3.5 Folder availability

Create `lib/data/services/folder_status_service.dart`:

```dart
enum FolderAvailability { exists, missing, unknown }

abstract interface class FolderStatusService {
  /// Returns one entry for every unique normalized path. Paths without a
  /// completed probe before the batch deadline are [FolderAvailability.unknown].
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  );
}
```

Semantics:

- `exists`: a probe completed and confirmed the directory exists.
- `missing`: a probe completed and definitively confirmed that the path is not
  an existing directory: a valid non-directory, or file/path-not-found while
  the path’s volume root is confirmed to be an accessible directory.
- `unknown`: not checked, permission denied, I/O error, unavailable/disconnected
  drive, ambiguous not-found whose volume root cannot be confirmed, timeout,
  cancellation, or any other non-definitive result. Unknown never produces a
  missing badge or a missing-filter match.

Implementation constraints:

- Normalize with `p.normalize()` and deduplicate. Empty/invalid paths are
  `unknown`.
- Read directory metadata only. Never list contents, recurse, open files,
  inspect videos, or write anything.
- Run the batch in a single background isolate so the UI isolate is never
  blocked. The worker probes one path at a time; this keeps at most one
  filesystem operation outstanding and makes teardown deterministic.
- Use the existing `win32`/`ffi` dependency for a probe that preserves error
  codes (for example `GetFileAttributesW` plus `GetLastError`). Do not use a
  bare boolean probe that can collapse access-denied or I/O failures into
  `false`. Valid directory attributes are `exists`; a valid non-directory is
  `missing`. For a not-found/path-not-found result, first confirm (once per
  unique volume root, cached for the batch) that the root is an accessible
  directory; only then is the target `missing`. Root failure, access-denied,
  not-ready, network failures, and all other errors are `unknown`. No new
  dependency is added.
- Enforce a 10-second batch deadline. On expiry, kill the worker isolate, await
  its exit/teardown, and return `unknown` for every path without a completed
  result. The service must not return before its worker has terminated.
- A new batch must not start until the previous worker has terminated. If
  teardown cannot be confirmed, refresh remains disabled rather than spawning
  another worker; this prevents accumulation on hung/disconnected drives.
- Accept an injectable probe/service seam for tests. Do not cache results
  beyond the provider lifetime; recheck on entry changes and explicit refresh.

This is read-only metadata checking, not the Phase 5 recursive video scan.

## 4. Branding relocation and sizing

Explicit small UI change, no redesign:

1. Remove `AppFullLogo` and its import from `HomePage`. The Home page keeps its
   existing empty-state content and copy.
2. In `SettingsPage`, place a centered `AppFullLogo` at the top of the scroll
   content, at the same relative position the logo occupied on Home (before
   the first content section), with the existing 24 px rhythm above/below.
3. Render it at `width: 280` instead of 220. The asset is 760×570
   (4:3); `BoxFit.contain` preserves the aspect ratio, and the Japanese
   subtitle grows from roughly 9 px to roughly 12 px so it is readable.
   No cropping, stretching, new asset, or SVG dependency is introduced.
4. Keep `AppShell` branding exactly as it is: compact icon collapsed, compact
   icon + `Anime Library` text expanded.
5. Leave the original `docs/anime-library-icon.svg` and
   `docs/anime-library-logo.svg` untouched and continue using the existing
   rasterized PNGs.
6. Update the `AppFullLogo` doc comment to refer to Settings rather than Home.

The logo uses purple text and a transparent background, so it remains legible
on both AMOLED `#000000` and Porcelain `#F7F5F0` surfaces; this will be checked
manually and visually in both themes.

## 5. Files to add or modify

### New files

| File | Purpose |
|---|---|
| `lib/features/library/library_models.dart` | Library entry model, sort/filter enums, immutable filter state, labels |
| `lib/features/library/library_query.dart` | Pure search/filter/sort/view computation |
| `lib/features/library/library_providers.dart` | Entries, categories, filter controller, sort controller, folder availability wiring |
| `lib/features/library/widgets/library_toolbar.dart` | Search, sort, filter button, result count, active filter chips, refresh action |
| `lib/features/library/widgets/library_filter_dialog.dart` | Category/status/quick-filter dialog with any/all and clear actions |
| `lib/features/library/widgets/library_loading_grid.dart` | Static skeleton grid for loading |
| `lib/shared/widgets/anime_poster_card.dart` | Reusable 2:3 poster card with badges, placeholder, hover, and actions (also suitable for Phase 6) |
| `lib/data/services/folder_status_service.dart` | Three-state, bounded, single-flight read-only folder metadata checks |
| `test/features/library/library_query_test.dart` | Pure search/filter/sort/result-count tests |
| `test/features/library/anime_poster_card_test.dart` | Card badges, placeholder, hover/action behavior, and title handling |
| `test/data/services/folder_status_service_test.dart` | Existence, unknown-state, deadline/teardown, and batch-bound tests |
| `test/features/library/library_branding_test.dart` | Home absence / Settings presence and logo sizing (or extend `app_brand_test.dart`) |

### Modified files

| File | Change |
|---|---|
| `lib/features/library/library_page.dart` | Replace the list with toolbar + poster grid + states; keep FAB, empty state, edit/delete orchestration |
| `lib/data/repositories/anime_repository.dart` | Add `AnimeLibraryEntry` and `watchLibraryEntries()`; keep existing API |
| `lib/data/repositories/settings_repository.dart` | Add sort keys, parsing, and atomic get/set |
| `lib/core/bootstrap/app_bootstrap.dart` | Load and expose `initialLibrarySort` |
| `lib/core/theme/theme_controller.dart` | No behavior change expected; use as the pattern for the sort controller |
| `lib/features/home/home_page.dart` | Remove the full logo only |
| `lib/features/settings/settings_page.dart` | Add the centered larger logo at the top |
| `lib/shared/widgets/app_brand_mark.dart` | Update doc comment; optionally make the default width match Settings |
| `test/features/library/library_page_test.dart` | Rewrite for grid/toolbar/search/filter/sort while preserving behavioral coverage |
| `test/features/shell/app_brand_test.dart` | Update logo placement expectations |
| `test/data/repositories/anime_repository_test.dart` | Add category-aware stream tests |
| `test/data/repositories/settings_repository_test.dart` | Add sort persistence/parsing tests |
| `test/features/settings/settings_page_test.dart` | Only if the larger logo changes existing scrolling assumptions |

No changes to:

- `lib/data/db/tables.dart`, `database.dart`, `database.g.dart`, or
  `drift_schemas/`; schema stays version 1.
- `pubspec.yaml` / `pubspec.lock`; no new dependency.
- Original `docs/*.svg` files.
- Phase 3 poster lifecycle, storage resolution, startup, or form logic beyond
  what is required to host the new page.

## 6. Testing strategy

### Unit tests

- **Pure query layer**:
  - Search trims, ignores case, matches substrings, handles empty/whitespace,
    Japanese/emoji/long titles, and returns no results without throwing.
  - Category matching any/all, including empty selections and stale/deleted
    category IDs.
  - Multiple watch statuses OR; favourite/no-episodes/missing-folder constraints
    AND; combinations with search.
  - `video_count == 0` matches; `NULL`/positive values do not.
  - Missing-folder matching only for `FolderAvailability.missing`; `exists`,
    `unknown`, and unchecked paths do not match.
  - All five sort orders, null `episode_total` last, stable tie-breaking, and
    result counts (`visible of total`).
- **Repository**:
  - `watchLibraryEntries()` groups category IDs correctly, avoids duplicate
    rows, updates when anime or links change, and leaves `watchAllAnime()`
    behavior intact.
- **Settings**:
  - Sort serialization for every option; invalid/missing keys fall back to
    title A–Z; both keys are written atomically; values survive database
    reopen.
- **Folder status service**:
  - Existing and confirmed-missing temp directories; normalized, deduplicated
    path keys; every input has an entry in the result.
  - Permission denied, I/O error, unavailable/disconnected drive, deadline
    expiry, cancellation, and paths not reached before the deadline map to
    `unknown`; none map to `missing`.
  - A not-found result with an accessible volume root maps to `missing`; the
    same result with an inaccessible/disconnected root maps to `unknown`.
  - Only a completed definitive not-found (with accessible root) or a valid
    non-directory maps to `missing`.
  - The worker is a background isolate, probes one path at a time, and is
    killed and awaited on deadline; no result is returned before teardown.
  - Empty/invalid paths are `unknown`; checks never list contents, inspect
    videos, or write.
  - No overlapping batch can start before the prior worker terminates.
- **Folder availability controller**:
  - Retains the last completed snapshot while checking; tracks
    `hasCompletedCheck`, `isChecking`, and `unknownCount`.
  - A `refresh()` during a running batch does not start a second batch and
    coalesces into at most one follow-up.
  - Results are ignored after disposal; a late result cannot overwrite a newer
    snapshot.
- **Sort controller**:
  - Loads the bootstrap value; updates optimistically; persists; reverts on
    persistence failure.

### Widget tests

- Update `library_page_test.dart` to cover:
  - Empty library + Add FAB/empty action.
  - Loading skeleton; stream error + working retry.
  - Grid cards: titles, poster/placeholder, favourite, watch status, no-episode
    chip, missing-folder chip, menu actions, and opening Edit.
  - Delete cancel/confirm cleanup/failure with the new card menu selectors.
  - Instant search (case-insensitive), clear search, and distinct no-results
    copy/action.
  - Category any/all, status, favourites, no-episodes, and missing-folder
    filters; active chips; result count; clear all.
  - Sort selection changes order; persisted sort survives a full app restart
    with the same database; persistence failure reverts and shows an error.
  - Responsive card sizing at 900 and 1280 px widths and hover/focus behavior.
  - Fake `FolderStatusService` override so widget tests never touch real drives.
  - While a fake check is pending, the grid remains scrollable/clickable and
    cards remain usable; the previous snapshot stays visible and unchecked
    paths get no missing badge.
  - A fake `unknown` (permission/IO/deadline) never shows the badge or matches
    the missing filter; a completed `missing` does. The filter is disabled only
    until the first completed check.
  - Refresh is disabled while checking; repeated taps produce one service call
    and at most one coalesced follow-up.
- Update `app_brand_test.dart`:
  - Home no longer contains `AppFullLogo`.
  - Settings contains the full logo at width 280.
  - Sidebar collapsed/expanded branding remains unchanged.
- Add card-specific tests for placeholder generation, title truncation, badge
  visibility, semantics, and image error fallback. Prefer asserting exposed
  widgets/keys over decoding real images; use a temporary PNG only where
  decoding is essential.

### Existing-test preservation

- Keep all Phase 1/2/3 tests passing; only selectors/expectations that describe
  the old list or Home logo should change.
- Keep the empty-library copy and add-button keys stable to minimize churn.
- Keep delete confirmation wording and cleanup assertions unchanged in intent.
- Run `dart format --output=none --set-exit-if-changed lib test`,
  `flutter analyze`, the full `flutter test`, and Windows debug/release builds.

## 7. Manual verification checklist

- [ ] `flutter pub get`, formatting, analysis, full tests, and Windows
      debug/release builds pass with no new dependencies.
- [ ] Launch the app; the Anime page shows the responsive 2:3 poster grid with
      the Add anime FAB; cards reflow at 900, 1280, and 1920 px widths.
- [ ] Verify posters render at 2:3 without distortion; missing/invalid poster
      files show the tonal first-letter placeholder without crashing.
- [ ] Verify favourite, watch-status, “No episodes” (when a record has
      `video_count = 0`), and “Folder missing” indicators, including tooltips.
- [ ] While folder checks run, the grid stays scrollable and cards remain
      usable; unchecked/unknown paths show no missing badge and do not match
      the missing filter.
- [ ] Confirm only a definitive missing result shows the badge and matches the
      filter. Use the automated fake-service tests for permission/IO/timeout
      cases, or a safe temporary inaccessible path if one is available; never
      change permissions on real anime folders.
- [ ] If a safe disconnected/network root is available, confirm it stays
      `unknown` (no badge, no missing-filter match), not missing.
- [ ] Search is instant and case-insensitive; titles with Japanese text,
      emoji, and long names render/search correctly; clearing search restores
      results.
- [ ] Filters work individually and together: category any/all, multiple watch
      statuses, favourites only, no episodes only, missing folder only; active
      chips and result count update immediately. Unknown paths never match the
      missing filter.
- [ ] Rename a temporary test anime folder (never a real user folder) and use
      the refresh action; the missing badge/filter appears and no files in that
      folder are touched. Restore the temp folder afterwards.
- [ ] Trigger refresh repeatedly while a check is running; only one batch runs,
      the UI stays responsive, and after the deadline unfinished paths become
      `unknown` without leaving accumulating work.
- [ ] Confirm checks only read directory metadata: no folder contents are
      listed, no videos are inspected, and no anime files/folders change.
- [ ] Change each sort option; restart the app and confirm the same sort is
      selected and applied. Verify title sorting is case-insensitive.
- [ ] Confirm empty, loading, error/retry, and no-results states and their
      actions; confirm delete cancel/confirm from a card and that poster
      cleanup/original folders behave exactly as in Phase 3.
- [ ] Open Settings: the full logo is at the top, the Japanese subtitle is
      readable, the aspect ratio is correct, and the page still scrolls and
      manages categories. Confirm Home no longer shows the full logo.
- [ ] Check AMOLED and Porcelain themes for the grid, badges, placeholders, and
      Settings logo; verify collapsed/expanded sidebar branding is unchanged.
- [ ] Confirm `docs/anime-library-icon.svg` and
      `docs/anime-library-logo.svg` are unchanged and no schema version, user
      data, thumbnails, or original anime files were modified.

## 8. Risks, dependencies, and unresolved decisions

### Dependencies

- None. Use Flutter/Material, Riverpod, Drift, `path`, `dart:io`,
  `dart:isolate`, and the existing `win32`/`ffi` dependency.
- No schema migration, code generation, or new asset is required.

### Risks and mitigations

- **Folder checks on slow/disconnected drives**: metadata calls can hang.
  Mitigate with one background worker isolate, one outstanding probe, a 10 s
  batch deadline, kill/teardown before returning, single-flight/coalesced
  refresh, and a non-blocking grid using the last snapshot; never scan contents.
- **Unknown must not be shown as missing**: permission denied, I/O errors,
  timeouts, and incomplete checks stay `unknown`; only a definitive completed
  probe can mark `missing`.
- **Probe API fidelity**: a bare `Directory.exists()` can collapse access-denied
  into `false`; use the existing win32 error-code-aware probe and map every
  non-definitive error to `unknown`.
- **Disconnected drive mistaken for missing**: a not-found error alone is
  ambiguous. Confirm the volume root is accessible before accepting it as
  `missing`; otherwise keep the path `unknown`.
- **Worker teardown**: if a timed-out isolate cannot terminate promptly, the
  controller keeps refresh disabled rather than starting another batch, so work
  cannot accumulate.
- **Sequential checks**: one worker probes paths one at a time. Local metadata
  checks are fast; on a large/slow library the deadline can leave a tail
  `unknown`. This is a deliberate safety trade-off; the UI stays responsive and
  a later refresh resolves it.
- **Missing-folder state is not persisted**: it is computed per session and may
  be stale after external changes. The refresh action covers this; Phase 5
  adds the definitive re-link/scan workflow.
- **No-episodes data is mostly unavailable until Phase 5**: normal records have
  `video_count = NULL`. The filter is implemented against `0` and clearly
  labeled so users are not misled.
- **Unicode case folding**: Dart `toLowerCase()` is better than SQLite NOCASE
  but is not full locale-aware collation. Acceptable for the target library;
  document if unusual locale-specific ordering appears.
- **Image decoding in tests**: avoid depending on real image decoding for every
  card test; assert widget configuration/placeholder paths and use a temp PNG
  only for the rendering smoke test.
- **Existing test expectations**: the Phase 3 list and Home logo tests are
  intentionally rewritten; behavior-level assertions must remain.
- **Filter dialog space**: a 560 px dialog fits the 900 px minimum window; verify
  at 900×600 and with the expanded sidebar.
- **Logo readability**: 280 px is the proposed compromise; if the subtitle is
  still not clear on a real display, increase to 300 px without changing the
  assets or aspect ratio.

### Decisions taken unless the reviewer directs otherwise

1. **Filter presentation**: modal dialog (desktop-friendly) rather than a
   persistent side panel or mobile bottom sheet.
2. **Episode-count sort**: `episode_total` descending with nulls last; not
   `video_count`, which is Phase 5 data.
3. **Card interaction**: card tap opens Edit until the Phase 5 detail page
   exists; Edit/Delete remain available from the card menu.
4. **Folder status**: three states (`exists`/`missing`/`unknown`). Only a
   completed definitive false is `missing`, and a not-found result is accepted
   only after the volume root is confirmed accessible; permission/IO errors,
   disconnected roots, timeouts, and incomplete checks are `unknown`. One
   background isolate probes one path at a time; a 10 s batch deadline triggers
   kill/teardown before returning; refresh is single-flight with at most one
   coalesced follow-up; no persistence. The total deadline, not a per-path
   timer, is the timeout because a hung OS call cannot be cancelled in place.
5. **Logo width**: 280 px on Settings; Home logo removed entirely; sidebar
   unchanged.
6. **Search scope**: title only; no folder/description matching.
7. **No grid/list selector and no grid-density setting** in Phase 4; list/grid
   switching and density are possible future enhancements only.

## 9. Explicit exclusions

The following stay out of Phase 4:

- Phase 5: anime detail page, recursive video scanning, `video_count` /
  `last_scanned_at` updates, Open in Explorer, missing-folder re-link, re-scan.
- Phase 6: Home favourites, custom Home tabs, `HomeTabRepository`, tab
  management, add-to-home-tab controls.
- Phase 7: AniList integration, autofill, cover downloading, HTTP dependency.
- Phase 8: backup/restore, archives, orphan thumbnail cleanup, import/export.
- Phase 9: final packaging, installer, About/version page, full legal metadata.
- Out of scope by decision: database schema migration, notes field, poster
  downscaling or image dependency, grid/list selector, grid density setting,
  bulk import, playback, non-Windows targets, moving/renaming/deleting original
  anime folders or files, and modification of Phase 1–3 storage/theme/form
  behavior beyond the branding move and library page replacement.
