# Phase 8 — Home Collections Controls & Bulk Anime Operations

Status: Revised implementation plan (updated after manual QA and a confirmed scope decision; application code follows this revised scope).
Project: AnimeLibrary (Flutter, Windows desktop, Drift/SQLite schema v4).
Scope: Home page search/sort/filter for every Home collection (Default/Favourites and every custom collection); bulk selection and bulk operations on the main Anime Library page, the Home Default/Favourites collection, and every custom Home collection; membership-only removal from the active custom collection; and safe bulk deletion.

Baseline note: Phase 7 (Season Posters) changes are present in the worktree and uncommitted. All Phase 8 work must be additive and must preserve those edits, including in files that Phase 7 also modified (`anime_repository.dart`, `anime_management_service.dart`, `anime_management_service_test.dart`, etc.).

Revision note: Following manual QA and a new confirmed decision, bulk selection and bulk operations are now available on **every custom Home collection** as well as on the Home Default/Favourites collection and the main Anime Library page. The previous restriction that omitted bulk controls and bulk operations from custom Home collections is superseded. Custom collections support individual select/deselect, Select All (visible only), Clear Selection, Favourite selected, Unfavourite selected, Delete from Library (shared safe confirmation), Add to collections, Remove from this collection (membership-only, separate from Library deletion), and Done/exit selection. Search, sorting, and filtering remain unchanged on every Home collection and on Library.

---

## 1. Current Architecture Findings

### 1.1 Application shell and navigation

- `lib/core/router/app_router.dart`
  - `StatefulShellRoute.indexedStack` defines three branches: Home (`/home` -> `HomePage`), Anime (`/anime` -> `LibraryPage`, with child routes `/anime/new`, `/anime/:animeId/edit`, `/anime/:animeId`), and More (`/more`). The player route is outside the shell.
  - Because the shell uses `indexedStack`, both `HomePage` and `LibraryPage` remain mounted when switching sidebar destinations. Page-local state persists across sidebar switches unless it is explicitly cleared.
- `lib/features/shell/app_shell.dart`
  - `StatefulWidget` with a `NavigationRail`; `_onDestinationSelected` calls `navigationShell.goBranch(index, initialLocation: index == currentNavigationIndex)`.
  - Currently not a `ConsumerStatefulWidget`, so it cannot clear Riverpod selection state on branch changes without a small conversion.

### 1.2 Home page and Home collections

- `lib/features/home/home_page.dart`
  - `_HomePageState` uses `homeSelectionProvider` (shared provider) for selection. Selection is available on the Default/Favourites collection and every custom collection: select via `HomeCollectionTabs` Select button or card long-press/right-click (`_startSelectionWith`), toggle by tapping a card/checkbox, Escape exits selection through `CallbackShortcuts`, switching collection tabs clears selection (`_selectCollection`), and `_exitSelectionMode` is a no-op when inactive and empty. Selection and bulk actions are scoped to the active collection's visible entries; tab switches always clear selection.
  - `_entriesFor(...)` builds the entries of the currently selected Home collection (Default/Favourites or any custom collection) from `homeMembershipsProvider` (`Map<int, Set<int>>`) and sorts only by case-insensitive title A-Z with `anime.id` tie-break. There is no Home search, sort selector, filter, active-filter chips, or no-results state. Home controls must be added for every collection type while keeping entries strictly scoped to the selected collection's membership.
  - `selectedVisibleIds = _selectedIds.intersection(visibleIds)` is already used for the Home selection count and operations.
  - Slivers: `ContinueWatchingRow`, `HomeCollectionTabs`, `HomeSelectionBar` (rendered while selection mode is active on any Home collection), empty states (`home-empty-default`, `home-empty-collection`), and a `SliverGrid` (`home-collection-grid`) of `AnimePosterCard`s with keys `home-anime-card-${anime.id}`, `onLongPress`, and `showMenu: false`.
  - Existing selection actions: Add to collections (`showAssignCollectionsDialog`) is available on every Home collection; Remove from Home (`showRemoveHomeDialog`, optionally followed by `showDeleteHomeDatabaseDialog`, then `HomeCollectionService.removeFromHome(ids, deleteFromDatabase: ...)`) is retained on the Default/Favourites collection; custom collections expose a separate membership-only Remove from this collection action backed by `HomeCollectionRepository.setCollectionMembership`/`applyCollectionChanges` (removes only the active custom collection link). All Home collections also expose Select All, Clear Selection, Favourite, Unfavourite, and Delete from Library (shared safe dialog/service). All actions exit selection on success and show count snackbars. Existing dialogs/services and custom collection management flows remain unchanged.
- `lib/features/home/home_providers.dart`
  - `homeCollectionsProvider`, `homeMembershipsProvider`, `selectedHomeCollectionProvider` (`SelectedHomeCollectionController`), and `continueWatchingProvider`.
- `lib/features/home/widgets/home_selection_bar.dart`
  - Presentational bar with `surfaceContainerHigh`, radius 12, `outlineVariant` border, horizontal scroll, count key `home-selection-count` (`'$selectedCount selected'`), buttons keyed `home-add-to-collections-button`, `home-remove-from-home-button`, and Done at `home-selection-clear`. Buttons are disabled when `selectedCount == 0`.
- `lib/features/home/widgets/home_collection_tabs.dart`
  - Tabs keyed `home-collection-tab-default` / `home-collection-tab-${id}`, `home-new-collection-button`, menu `home-collection-menu`, and Select button `home-select-button` (shown on the active collection when selection mode is off; hidden while selecting).
- `lib/features/home/widgets/collection_dialogs.dart`
  - `showRemoveHomeDialog(context, count)` returns `bool?` (cancel/remove-only/also-delete-database), keys `remove-home-dialog`, `remove-also-delete-checkbox`, `remove-home-cancel`, `remove-home-confirm`.
  - `showDeleteHomeDatabaseDialog(context, count)` returns `bool`, key `delete-home-database-dialog`, keys `delete-home-database-cancel`, `delete-home-database-confirm`.
  - `showAssignCollectionsDialog` edits custom collections only (excludes Default).
- Home collection semantics:
  - `lib/data/db/tables.dart`: `home_tab` (`is_default`), `anime_home_tab` (`anime_id`, `home_tab_id`, cascade FKs).
  - `lib/data/repositories/anime_repository.dart`: `_syncDefaultCollectionMembership` keeps the built-in Default collection membership aligned with `anime.is_favorite` inside insert/update/favourite transactions.
  - `lib/data/repositories/home_collection_repository.dart`: `watchCollections`, `watchMemberships`, `applyCollectionChanges`, `setCollectionMembership`, `removeFromHomeMemberships` (sets `isFavorite=false`, bumps `updatedAt`, removes all `anime_home_tab` links). `applyCollectionChanges`/`setCollectionMembership` update only `anime_home_tab` links in one transaction; removing a custom collection ID deletes only that membership and never touches the anime record, favourite flag, updatedAt, other collection links, posters, or files.
  - `lib/data/services/home_collection_service.dart`: `removeFromHome(ids, deleteFromDatabase:)` dedupes/sorts IDs; non-destructive removal uses `removeFromHomeMemberships`; destructive removal loops IDs and calls `AnimeManagementService.deleteAnime`, ignoring `AnimeNotFoundException`, returning `HomeRemovalResult { removedCount, deletedCount }`.
  - Existing custom collection management (create/rename/reorder/delete, `AssignCollectionsDialog` membership changes, Remove from Home) is the source of truth for membership and remains unchanged by Phase 8 controls. Custom Home collections now support full bulk selection and bulk actions; membership removal uses the existing repository membership-only operations, while `HomeCollectionService.removeFromHome` remains the Default/Favourites Remove from Home flow.

### 1.3 Main Anime Library page

- `lib/features/library/library_page.dart`
  - `_LibraryPageState` owns `_searchController` (initialized from current filter query) and `_gridScrollController`.
  - Watches `libraryEntriesProvider`, `libraryCategoriesProvider`, `libraryFilterControllerProvider`, `librarySortControllerProvider`, `appSettingsProvider`, conditional `folderAvailabilityProvider`, `storagePathsProvider`, `episodeCountsProvider`.
  - When entries exist, computes `buildLibraryView(...)` in build. Body is a `Column` of `LibraryToolbar` and either the grid (`library-grid`, cards keyed `anime-card-${anime.id}`) or `_NoResults` (`clear-search-and-filters-button`).
  - Cards currently pass only `onOpen`, `onEdit`, `onDelete`; no selection mode is implemented.
  - Single delete: `showDeleteAnimeDialog` then `animeManagementServiceProvider.deleteAnime(anime.id)`, snackbar `'Anime removed from library.'`.
  - FAB key `add-anime-button`; AppBar title `Anime`.
- `lib/features/library/library_models.dart`
  - `enum CategoryMatchMode { any, all }`.
  - Immutable `LibraryFilterState`: `query`, `categoryIds`, `categoryMatchMode`, `watchStatuses`, `favoritesOnly`, `noEpisodesOnly`, `missingFolderOnly`; `hasQuery`, `hasActiveFilters`, `activeFilterGroupCount`, `copyWith`, `clearFilters()` (keeps query), `clearAll()`.
  - Label helpers `librarySortLabel`, `watchStatusLabel`.
- `lib/features/library/library_query.dart`
  - Pure, UI-independent `buildLibraryView({entries, filters, sort, folderAvailability, existingCategoryIds})` returning `LibraryView { visible, total, isEmpty }`.
  - Search matches title only (trimmed, lowercase substring). Categories intersect with `existingCategoryIds`, then `any`/`all` matching. Watch statuses are OR-combined; quick filters AND-combined. Sorts: title A-Z, title Z-A, recently added, recently edited, episode count (descending, nulls last), with deterministic tie-breakers. `total` is the pre-filter entry count.
- `lib/features/library/library_providers.dart`
  - `libraryEntriesProvider` (Drift stream via `watchLibraryEntries`), `libraryCategoriesProvider`.
  - `LibraryFilterController` (`libraryFilterControllerProvider`): session-only filter state with `setQuery`, `clearQuery`, `toggleCategory`, `removeCategory`, `setCategoryMatchMode`, `toggleWatchStatus`, `removeWatchStatus`, `setFavoritesOnly`, `setNoEpisodesOnly`, `setMissingFolderOnly`, `clearFilters`, `clearAll`.
  - `LibrarySortController` (`librarySortControllerProvider`): build reads `appBootstrapProvider.initialLibrarySort ?? titleAsc`; `setSort` updates optimistically and persists via `settingsRepositoryProvider.setLibrarySort`, reverting and rethrowing on failure.
  - `FolderAvailabilityController` / `folderAvailabilityProvider`.
- `lib/features/library/widgets/library_toolbar.dart`
  - Reads Library providers directly (search, sort, categories, folder availability). Includes search field (`library-search-field`, clear `library-search-clear`), sort menu (`library-sort-menu`, items `library-sort-option-${name}`), filters button (`library-filters-button`, active dot `library-filters-active-dot`), refresh folders (`library-refresh-folders`), result count (`library-result-count`), unknown-folder caption, and active filter chips (`filter-chip-category-${id}`, `filter-chip-status-$status`, `filter-chip-favorites`, `filter-chip-no-episodes`, `filter-chip-missing-folder`, clear `library-clear-filters`). Narrow layout stacks search and wraps buttons at `AppLayout.narrowBreakpoint`.
- `lib/features/library/widgets/library_filter_dialog.dart`
  - Reads Library providers directly. Desktop dialog (radius 28, max width 560) with close `filter-dialog-close`, category chips `filter-category-${id}`, match mode `filter-category-match-mode`, status chips `filter-status-$status`, quick filter switches `filter-favorites-switch`, `filter-no-episodes-switch`, `filter-missing-folder-switch`, clear `filter-dialog-clear-all`, done `filter-dialog-done`. Changes apply immediately.

### 1.4 Shared card, dialogs, and UI conventions

- `lib/shared/widgets/anime_poster_card.dart`
  - `AnimePosterCard` already supports selection: `selectionMode`, `selected`, `onToggleSelected`, `onLongPress`, `showMenu`.
  - In selection mode: card tap calls `onToggleSelected ?? onOpen`; top-right controls (status dot and overflow menu) are hidden; a checkbox appears top-left with key `home-card-checkbox-$animeId`; selected card uses primary border width 2 and semantics includes "Selected"; checkbox semantic labels "Select anime"/"Deselect anime"; favourite badge shifts down to avoid the checkbox.
  - Outside selection mode: tap opens, hover scale, overflow menu `anime-menu-$id` with edit/delete items.
  - Issue for reuse: the checkbox key prefix is Home-specific (`home-card-checkbox-`). Existing Home tests rely on it.
  - Phase 8 card selection props (`selectionMode`, `selected`, `onToggleSelected`, `onLongPress`) are wired on Home for the Default/Favourites collection and every custom collection while selection mode is active.
- `lib/shared/widgets/delete_anime_dialog.dart`
  - Single-delete confirmation text explicitly states only the library entry and copied poster are removed while original anime folder/files remain untouched; confirm key `confirm-delete-anime-button`.
- `lib/features/library/widgets/library_loading_grid.dart`
  - `libraryGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, crossAxisSpacing: 16, mainAxisSpacing: 20, childAspectRatio: 2/3)`; loading skeleton key `library-loading-grid`.
- Theme/layout:
  - `lib/core/theme/app_layout.dart`: `pagePadding 24`, `groupGap 16`, `itemGap 12`, `narrowBreakpoint 720`, `wideBreakpoint 1000`.
  - Material 3 surfaces (`surfaceContainerHigh` toolbars, radius 12, `outlineVariant` borders), poster cards radius 14. New controls should follow these existing patterns and use stable keys for widget tests.
- `lib/core/models/library_sort.dart`: `LibrarySortOption { titleAsc, titleDesc, recentlyAdded, recentlyEdited, episodeCount }` shared by settings and UI.

### 1.5 Data layer, favourite operations, and deletion safety

- `lib/data/db/tables.dart` (schema v4): `anime` has `title`, `folder_path`, `thumbnail_path`, `episode_current`, `episode_total`, `watch_status`, `is_favorite`, `video_count`, `created_at`, `updated_at`; `anime_category`; `home_tab`/`anime_home_tab`; `episode`/`episode_group` (nullable `thumbnail_path`); `setting`. Everything needed by Phase 8 already exists.
- `lib/data/repositories/anime_repository.dart`
  - `watchLibraryEntries()` streams `AnimeLibraryEntry { anime, categoryIds }` via left join.
  - `setAnimeFavorite({animeId, isFavorite})`: single transaction, throws `AnimeNotFoundException` if missing, sets `isFavorite` and `updatedAt`, calls `_syncDefaultCollectionMembership`, returns saved record. This is already an explicit, idempotent-by-value operation.
  - `deleteAnime(animeId)`: transaction deletes only the `anime` row; cascade FKs remove category/home/episode/season-group rows; throws `AnimeNotFoundException` when 0 rows.
- `lib/data/services/anime_management_service.dart`
  - `setFavorite` delegates to `AnimeRepository.setAnimeFavorite`.
  - `deleteAnime(animeId)`: loads record, loads season poster paths via `_loadSeasonPosterPaths` (`episodeRepository.getGroupThumbnails(animeId)` values deduped) **before** the DB cascade delete, deletes the DB record through `_repository.deleteAnime`, then calls `_deleteManagedPosterQuietly` for the main `thumbnail_path` and each season poster path. Cleanup failures are swallowed. No path operations touch `folderPath` or video files.
  - `lib/data/services/thumbnail_storage_service.dart`: `deletePoster` validates the path is a managed thumbnail under `userdata/thumbnails/` via `StoragePaths.thumbnailFilePath` (throws otherwise), ignores missing files, and only deletes that managed file. `copyPoster` names main posters `<animeId>_<random6>.<ext>` and season posters `<animeId>_s_<random6>.<ext>`, reading source files without modifying them.
- No bulk favourite or bulk delete methods exist on `AnimeManagementService` yet; Home removal has its own loop only for the Home flow.

### 1.6 Existing tests and patterns

- `test/features/home/home_collection_ui_test.dart` — Home collections, tabs, dialogs, and existing selection behavior (Select button enters with `'0 selected'`, long press starts selection with card selected, Escape exits, Done exits, tab changes clear selection, Add to collections, Remove from Home and also-delete flow). Existing custom collection creation/rename/reorder/delete and membership tests must remain green; Phase 8 updates prior custom-tab restriction assertions so custom collections expose selection in normal mode and clears selection on tab switch.
- `test/features/home/home_page_test.dart` — Continue Watching row.
- `test/features/library/library_page_test.dart` — Library empty/add, indicators, search, filters, sort persistence/revert, folder checks, edit/delete (asserts files preserved on cancel and cleaned on confirm), stream errors, loading grid.
- `test/features/library/library_query_test.dart` — pure engine coverage (search, categories any/all, statuses, quick filters, missing folders, all sort options, counts).
- `test/features/library/anime_poster_card_test.dart` — card rendering, badges, menu, hover, keyboard semantics, long title.
- `test/data/services/anime_management_service_test.dart` — create/edit/delete/favourite/posters including main and season poster cleanup on delete, DB failure keeps poster, source files untouched.
- `test/helpers/pump_test_app.dart` — overrides database/storage/folder/scan/season-detector/explorer providers.
- `test/helpers/sync_thumbnail_storage.dart` — synchronous fake thumbnail storage recording `copiedSources`, `deletedPaths`, with optional errors.
- Other tests touching deletion: `anime_detail_page_test.dart`, `season_posters_form_test.dart`, `anime_management_flow_test.dart`.

### 1.7 Reuse summary

Reusable logic/UI:
- Pure query engine and value types: `buildLibraryView`, `LibraryFilterState`, `CategoryMatchMode`, `LibrarySortOption`, `librarySortLabel`, `watchStatusLabel`.
- `AnimePosterCard` selection support.
- `AnimeManagementService.deleteAnime` cleanup pipeline and `ThumbnailStorageService.deletePoster` path validation.
- `AnimeManagementService.setFavorite` / `AnimeRepository.setAnimeFavorite` semantics.
- Toolbar/filter-dialog/chip look-and-feel (but not the provider-coupled widgets directly).
- Home selection bar visual style and keys; existing Home dialogs and flows.
- `HomeCollectionRepository.applyCollectionChanges` / `setCollectionMembership` for membership-only removal from the active custom collection (existing transaction validates records/collections and deletes only matching `anime_home_tab` links).

---

## 2. Home Collections Search/Sort/Filter Design (Default/Favourites and All Custom Collections)

### 2.1 State, scope, and independence

- Confirmed scope: Home search, sorting, and filtering apply to **every Home collection** — the built-in Default/Favourites collection and every custom Home collection. When a collection is selected, its controls operate only on that collection's anime entries derived from its `anime_home_tab` memberships.
- Add Home-only session state in `lib/features/home/home_providers.dart`:
  - `HomeCollectionFilterController extends Notifier<LibraryFilterState>` (`homeCollectionFilterControllerProvider`) exposing only the supported Home filter operations: `setQuery`, `clearQuery`, `toggleCategory`, `removeCategory`, `setCategoryMatchMode`, `toggleWatchStatus`, `removeWatchStatus`, `clearFilters` (keeps query), `clearAll`. It never changes `favoritesOnly`, `noEpisodesOnly`, or `missingFolderOnly` (always false), so custom collections are not implicitly filtered to favourites only.
  - `HomeCollectionSortController extends Notifier<LibrarySortOption>` (`homeCollectionSortControllerProvider`), default `LibrarySortOption.titleAsc` (matching current Home A-Z order). It is in-memory only: it does **not** read or write `initialLibrarySort`/`setLibrarySort` in settings.
- Home controllers are distinct provider instances from `libraryFilterControllerProvider` and `librarySortControllerProvider`. Changing Home controls never mutates Library controls and vice versa, and Home sort is not persisted across restarts.
- Categories for the dialog/chips come from the existing category stream (`libraryCategoriesProvider` or an equivalent `homeCategoriesProvider` over `categoryRepository.watchCategories()`); this is shared master data, not Library control state.
- Existing custom collection management remains the single source of truth for memberships: create/rename/reorder/delete collection, assign/unassign anime in `AssignCollectionsDialog`, and Remove from Home flows (`HomeCollectionRepository`, `HomeCollectionService`, `collection_dialogs.dart`, `home_collection_tabs.dart`) stay unchanged apart from the new `Remove from this collection` bulk action, which reuses the existing `HomeCollectionRepository.setCollectionMembership`/`applyCollectionChanges` operations without modifying repository/service code. Home search/sort/filter are read-only view transforms and never add, remove, or move collection members.

### 2.2 Query/view derivation

- Extract the current `_entriesFor` logic into an active-collection view helper/provider, e.g. `homeCollectionViewProvider` (or a pure `home_collections_query.dart` helper called from it):
  1. Resolve the selected collection from `selectedHomeCollectionProvider` and `homeCollectionsProvider` (Default/Favourites or any custom collection), preserving existing fallback behavior if the selected collection is missing/deleted.
  2. Gather entries **only** for that collection from `libraryEntriesProvider` and `homeMembershipsProvider`: include an entry only when `memberships[entry.anime.id]?.contains(selectedCollectionId) == true`. Do not fall back to all library entries, all favourites, or a union of collections.
  3. Run `buildLibraryView(entries: collectionEntries, filters: homeFilters, sort: homeSort, existingCategoryIds: categories.map((c) => c.id).toSet())`.
  4. `folderAvailability` is omitted/default because Home exposes no missing-folder filter; all quick-filter flags remain false.
- Resulting `LibraryView` supplies `visible` and `total` for the active collection only; `visibleIds = visible.map((e) => e.anime.id).toSet()` drives the grid and, for whichever Home collection is active (Default/Favourites or any custom collection), selection pruning and Select All. Entries belonging to other collections are never displayed or selectable from the active collection.
- Default sort `titleAsc` preserves the current title A-Z ordering (engine tie-breakers keep it deterministic). All five sort options and both watch-status/category filters apply equally to Default/Favourites and every custom collection.
- Search/sort/filter never change collection membership or selection storage; sorting does not change the visible set, while search/filter changes update `visibleIds` and prune active selection on the active Home collection (Default/Favourites or any custom collection) or Library to the new visible set (Section 4).
- Deleted categories are ignored by `buildLibraryView` (`existingCategoryIds` intersection), matching Library behavior.

### 2.3 UI and behaviour

- Add a Home collection controls row as a `SliverToBoxAdapter` after `HomeCollectionTabs`, shown whenever the selected Home collection (Default/Favourites or any custom collection) has at least one unfiltered entry (matching Library hiding its toolbar when empty and preserving existing Home empty states). The selection bar, if active, sits directly below the controls row and above the grid; it is rendered while selection mode is active on whichever Home collection (Default/Favourites or any custom collection) is selected.
- Controls apply to whichever collection tab is selected and mirror Library semantics with Home-distinct keys:
  - Search field `home-search-field` (hint `Search in this collection`), clear icon `home-search-clear`.
  - Sort menu `home-sort-menu` with all five `LibrarySortOption` items keyed `home-sort-option-${option.name}`; labels via `librarySortLabel`.
  - Filters button `home-filters-button` with active dot `home-filters-active-dot` and label `Filters` / `Filters (n)`.
  - Result count `home-result-count` (`'$visible of $total anime'`), where counts refer to the active collection.
  - Active filter chips for categories and watch statuses, plus `Clear all` key `home-clear-filters` calling `clearFilters` (keeps the search query, matching Library). Keys: `home-filter-chip-category-${id}`, `home-filter-chip-status-$status`.
- Filter dialog (`home-collection-filter-dialog` wrapper): categories (Any/All) and watch statuses only; no quick-filter switches (not part of Home requirements). Keys: `home-filter-dialog-close`, `home-filter-category-${id}`, `home-filter-category-match-mode`, `home-filter-status-$status`, `home-filter-dialog-clear-all`, `home-filter-dialog-done`. Changes apply immediately, mirroring the Library dialog.
- No-results state: when the active collection has entries but `view.visible` is empty, show `home-collection-no-results` with message depending on whether a query and/or filters are active, and a button key `home-clear-search-and-filters` that clears query and filters together (sort unchanged). When the collection itself is empty, keep existing `home-empty-default` / `home-empty-collection` behavior.
- Switching Home collection tabs re-derives entries exclusively from the newly selected collection's memberships; any active Home selection exits and clears (existing behavior), and the newly active tab (Default/Favourites or any custom collection) starts in normal mode with the Select button visible and no selection bar/checkboxes. Home query/filter/sort state is retained as Home-only state and re-applied to the newly selected collection's entries, never to entries from the previous collection or other collections; search/sort/filter remain available on every collection. Custom collection membership changes from existing dialogs/flows and bulk actions update the active view live via the Drift streams. Interacting with Home controls must not alter Library page state.
- Reuse strategy for UI:
  - Extract the presentational parts of `LibraryToolbar` and `LibraryFilterDialog` into shared, provider-free widgets (`lib/shared/widgets/anime_query_toolbar.dart`, `lib/shared/widgets/anime_filter_dialog.dart`) driven by pure values and callbacks plus a key set object. `LibraryToolbar`/`LibraryFilterDialog` become thin provider-bound wrappers preserving every existing key, text, and Library-only feature (refresh button, unknown-folder caption, quick filters). Home adds thin provider-bound wrappers (`home_collection_toolbar.dart`, `home_collection_filter_dialog.dart`) using Home controllers. This avoids duplicating control logic while keeping Home and Library state independent and avoiding unrelated Library behavior changes.

---

## 3. Bulk-Selection UX (Library Page and Every Home Collection)

### 3.1 Selection availability and entry/exit

- **Availability:** Bulk selection and bulk action bars are available on the main Anime Library page, on the Home **Default/Favourites** collection, and on **every custom Home collection**. Every Home collection tab exposes the Select button, selection entry via long-press/right-click, selection bar, and card selection states; bulk actions are scoped to the active collection's visible entries.
- **Enter selection:**
  - Home: `home-select-button` in `HomeCollectionTabs` is shown on the active Home collection (Default/Favourites or any custom collection) whenever selection mode is off; card long-press/right-click on any Home collection starts selection with that card selected (or toggles it when already selecting).
  - Library: AppBar `Select` action (`library-select-button`, enabled when entries exist and selection mode is off) and card long-press/right-click (`_startSelectionWith`). Both entry paths enter with 0 selected (button path) or with the long-pressed card selected.
- **Exit selection:** Done/Exit button in the selection bar and Escape shortcut (`CallbackShortcuts`) exit and clear. Selection also clears on any Home collection tab switch (including Default -> custom, custom -> Default, and custom -> custom), on sidebar destination switch (cross-page rule, Section 4), and after successful bulk actions. Switching tabs always exits selection and removes the selection bar; the newly active tab (Default or custom) starts in normal mode with the Select button visible and no selected items.
- **Selection bar:** rendered below the query toolbar and above the grid on Library, Home Default/Favourites, and every custom Home collection while selection mode is active. Shared visual shell (existing Home bar container style: `surfaceContainerHigh`, radius 12, `outlineVariant` border, horizontal scroll) with:
  - Selected count text key `home-selection-count` (Home, all collections, kept for compatibility) / `library-selection-count` (Library), text `'$selectedCount selected'` where count is selected ∩ visible.
  - `Select All`: selects all currently visible entries in the active collection/query; disabled when visible is empty. Keys `home-select-all-button`, `library-select-all-button`.
  - `Clear Selection`: clears selected IDs while staying in selection mode; disabled when none selected. Keys `home-clear-selection-button`, `library-clear-selection-button`.
  - `Favourite selected` (`home-favourite-selected-button` on every Home collection, `library-favourite-selected-button` on Library) and `Unfavourite selected` (`home-unfavourite-selected-button`, `library-unfavourite-selected-button`): disabled when selected count is 0; explicit set operations.
  - `Delete from Library` (error foreground, key `home-delete-selected-button` on every Home collection, `library-delete-selected-button` on Library): opens the shared bulk delete confirmation; disabled when selected count is 0. Labelled `Delete from Library` on Home to clearly distinguish it from `Remove from this collection`.
  - `Done`/exit: Home keeps key `home-selection-clear` (`Done` label, existing test dependency) on every collection; Library uses `library-selection-done`.
  - Home Default/Favourites retains existing `Add to collections` (`home-add-to-collections-button`) and `Remove from Home` (`home-remove-from-home-button`) buttons and their current flows. Remove from Home remains a Default/Favourites-specific membership action with its optional deletion flow; direct `Delete from Library` always uses the shared bulk delete flow.
  - Home custom collections expose `Add to collections` (`home-add-to-collections-button`, reusing `showAssignCollectionsDialog`) and a separate membership-only `Remove from this collection` button (`home-remove-from-collection-button`, neutral/default outline style, label `Remove from this collection`). The custom Remove button is not shown on Default/Favourites, and `Remove from Home` (`home-remove-from-home-button`) is not shown on custom collections. Removing from the active custom collection never deletes Library records or managed thumbnails (Section 6.3).
  - The bulk-action set is: Select All, Clear Selection, Favourite, Unfavourite, Delete from Library, Done, plus Home `Add to collections`; Default/Favourites uses `Remove from Home`, custom collections use `Remove from this collection`. No additional bulk actions are introduced.
- **Normal interactions when selection mode is inactive:** unchanged card tap opens detail/navigation, overflow menu remains available on Library, hover/focus works, Home cards keep `showMenu: false`. On every Home collection and Library, cards are in normal mode outside selection (tap opens; no checkbox; long-press/right-click starts selection). In selection mode, card tap toggles selection and never opens detail; top-right menu is hidden by the card; long-press/right-click toggles selection if already in selection mode, otherwise starts selection with that card.

### 3.2 Card changes

- Extend `AnimePosterCard` with an optional selection-checkbox key override (e.g. `Key? selectionCheckboxKey` or a key prefix parameter) so:
  - Home Default/Favourites keeps `home-card-checkbox-${anime.id}` unchanged (existing tests stay green).
  - Library supplies `library-card-checkbox-${anime.id}`.
- Existing `selectionMode`, `selected`, `onToggleSelected`, `onLongPress`, border, semantics, and badge positioning are reused as-is.
- Home passes selection props (selection mode, selected state, toggle and long-press callbacks) on every Home collection (Default/Favourites and custom) while selection mode is active; outside selection mode cards receive normal props only.

### 3.3 Selection under search/sort/filter changes and hidden items

- Selection is stored as anime IDs, but **the effective selection is always `selectedIds ∩ visibleIds`**. The displayed count, Select All, Favourite, Unfavourite, Delete from Library, Add to collections, and Remove actions use only effective visible IDs. On Home this applies on every collection (Default/Favourites and each custom collection).
- On Home, `visibleIds` comes only from the active collection's view (Default/Favourites or the selected custom collection); anime belonging to other collections are never selectable or actionable from the active collection. On Library, `visibleIds` comes from `libraryViewProvider`.
- When search or filters change (or a record disappears from the data stream), selection is pruned to the new visible IDs via `retainVisible(visibleIds)` triggered from a listener on the derived surface view provider. Hidden items are therefore deselected, cannot be acted on, and do not reappear selected if a filter is later cleared. On Home this listener applies to whichever collection (Default/Favourites or custom) is active; on Library it applies to `libraryViewProvider`.
- Sorting does not change the visible set, so selection is preserved.
- Filtering to zero visible items leaves selection mode active with `'0 selected'` (consistent with existing Home entry with zero selected); Done exits.
- Delete confirmation count/IDs are captured from effective visible selected IDs at the moment the dialog opens (Library or any Home collection). Deleted/missing IDs encountered during execution are skipped safely (Section 6).

### 3.4 Page-specific selection details

- **Home Default/Favourites:** selection operates on this collection's visible entries; entries in custom collections are never included in selection, count, or actions. Switching tabs (to a custom collection) exits and clears selection and removes the selection bar; the newly active tab shows its Select button in normal mode. Query/filter changes on Default prune selection; sorting preserves it. `Delete from Library` removes records from the library (all collections via cascade) after shared confirmation, but only for the selected visible anime of Default/Favourites. `Unfavourite selected` removes Default membership (`isFavorite=false`) so items disappear from the Default/Favourites view while custom collection memberships remain intact; Favourite adds Default membership. `Add to collections` and `Remove from Home` flows/dialogs remain unchanged on the Default/Favourites selection bar. After successful Favourite/Unfavourite/Delete/Add/Remove, exit selection; on error keep selection so the user can retry (pruning still applies as data streams update).
- **Home custom collections:** selection operates on the active custom collection's visible entries; entries in other custom collections or Default are never included in selection, count, or actions. Selection mechanics mirror Default: Select button, long-press/right-click, card taps/checkboxes, Escape, Done, Select All (visible only), Clear Selection, and `retainVisible` pruning on search/filter/data changes; sorting preserves selection. `Favourite selected` sets `isFavorite=true` (adds Default membership) while preserving all existing custom memberships, so records stay in the active custom collection. `Unfavourite selected` sets `isFavorite=false` (removes Default membership) while preserving all custom memberships, so records stay visible in the active custom collection as non-favourite members; only the Default view removes them. `Add to collections` reuses `showAssignCollectionsDialog` to manage memberships across custom collections while preserving the active collection's membership. `Remove from this collection` removes only the selected anime's membership in the **active** custom collection through `HomeCollectionRepository.setCollectionMembership(animeIds, collectionId: activeCollection.id, assigned: false)` (or equivalent `applyCollectionChanges(removeCollectionIds: [activeCollection.id])`), then exits selection and shows a count snackbar; it never deletes Library records, managed thumbnails, original files, favourite status, `updatedAt`, or memberships in other collections. `Delete from Library` uses the shared safe confirmation dialog and `AnimeManagementService.deleteAnimes` (Section 6) and is clearly distinct from `Remove from this collection`. After successful actions exit selection; on error keep selection. Switching tabs always exits selection and the newly active tab starts in normal mode. Query/filter changes on the active custom collection prune selection; sorting preserves it. Existing custom collection management (create/rename/reorder/delete, dialogs, membership assignment) remains unchanged.
- **Library:** selection operates on `view.visible`; changing search/filters prunes; sort preserves. While selection mode is active, the `Add anime` FAB is hidden (or omitted from `Scaffold.floatingActionButton`) so navigation cannot accidentally stack an add form on top of an active selection; card taps toggle instead of opening detail. After successful actions exit selection; on error keep selection.
- **Cross-page:** both pages remain mounted via `indexedStack`. When the user switches sidebar destinations, any active selection on either page exits and clears (implemented in `AppShell._onDestinationSelected` before `goBranch`). Returning to a page therefore always starts in normal mode with no hidden selected items.

---

## 4. Selection-State Management Strategy

### 4.1 State model and controller

Create `lib/shared/selection/anime_selection.dart`:

- Immutable `AnimeSelectionState`:
  - `bool selectionMode` (default false)
  - `Set<int> selectedIds` (unmodifiable, default empty)
  - getters `isEmpty`, `count`.
- `AnimeSelectionController extends Notifier<AnimeSelectionState>` with:
  - `build()` -> inactive/empty state.
  - `enterSelection()` -> active with existing/empty selection (no-op if already active).
  - `startSelectionWith(int animeId)` -> active with `{animeId}`.
  - `toggleSelected(int animeId)` -> only meaningful while active; adds/removes ID.
  - `selectAll(Iterable<int> visibleIds)` -> active; replaces selection with the supplied visible IDs.
  - `clearSelection()` -> keeps mode active, clears IDs.
  - `exitSelection()` -> resets to inactive/empty (no-op when already inactive and empty).
  - `retainVisible(Iterable<int> visibleIds)` -> if active, intersects `selectedIds` with the supplied set; skips notification if unchanged; leaves mode active even if empty.
- Two independent provider instances using the same controller class:
  - `homeSelectionProvider = NotifierProvider<AnimeSelectionController, AnimeSelectionState>(AnimeSelectionController.new)`
  - `librarySelectionProvider = NotifierProvider<AnimeSelectionController, AnimeSelectionState>(AnimeSelectionController.new)`
- Why providers instead of page-local fields: shared, unit-testable logic; both pages can share pruning/actions; `AppShell` can clear both on branch changes without callbacks through the widget tree; no provider-family API uncertainty (two standard `NotifierProvider`s over the same class).
- Existing Home tests/behaviour rely on local state semantics; migrating `_HomePageState` to `homeSelectionProvider` preserves those observable behaviours while enabling selection on every Home collection (Default/Favourites and each custom collection); tab switches still clear selection and the newly active tab starts in normal mode.

### 4.2 Derived views and pruning

- Add derived view providers:
  - Library: `libraryViewProvider` (entries + categories + Library filters + Library sort + folder availability -> `LibraryView`). `LibraryPage` reads loading/error state from `libraryEntriesProvider` as today and uses the view for toolbar/grid/selection.
  - Home: `homeCollectionViewProvider` (active Home collection — Default/Favourites or any custom collection — entries strictly from its memberships + Home filters + Home sort + existing category IDs -> `LibraryView` plus collection entry count; never entries from other collections). The same provider exposes the active collection and its `isDefault` flag so selection wiring is enabled for every Home collection and actions can distinguish Default/Favourites from custom collections.
- Each page watches its view provider and uses `ref.listen` on its `visibleIds` to call `selectionController.retainVisible(visibleIds)` when selection mode is active. On Home this listener is attached for whichever collection (Default/Favourites or any custom collection) is active; it prunes selection to the active collection's visible IDs. No state mutation occurs during build.
- All action handlers compute `effectiveIds = selection.selectedIds.intersection(visibleIds)` and use `effectiveIds` for counts, buttons, dialogs, and service calls. This is defense in depth against any transient stale ID.
- Selection state changes notify only the two watching pages; cards receive simple `selectionMode`/`selected` booleans; `Set` lookups are O(1).

### 4.3 Lifecycle, navigation, and deleted records

- Sidebar destination change: convert `AppShell` to `ConsumerStatefulWidget`; in `_onDestinationSelected`, call `ref.read(homeSelectionProvider.notifier).exitSelection()` and `ref.read(librarySelectionProvider.notifier).exitSelection()` when the destination click could change branch (safe for same-index clicks too), then `goBranch`.
- Home collection tab change: existing `_selectCollection` exits `homeSelectionProvider` selection before selecting the new tab. Any tab switch (Default <-> custom or custom <-> custom) therefore leaves selection off and removes the selection bar; the newly active tab starts in normal mode with the Select button visible (`0 selected` only after explicit entry). The Home view provider immediately re-derives entries strictly from the new collection's memberships under the retained Home query/filter/sort state, with no selection state carried across.
- Route navigation away from Library/Home via cards only occurs outside selection mode (selection mode taps toggle). FAB is hidden in Library selection mode. Returning from a detail/edit route outside selection mode shows normal mode; if selection state is inactive it stays inactive.
- Records deleted while selected (e.g., externally or via single delete in another view) disappear from the Drift stream, changing `visibleIds`; `retainVisible` prunes them automatically and the count updates. Bulk operations treat `AnimeNotFoundException` as "already gone" and skip/count it rather than failing.
- Error handling: bulk operations keep selection on failure; data stream updates still prune any records that were actually removed.

---

## 5. Favourite/Unfavourite Operation Design

### 5.1 Explicit idempotent bulk operation

- UI offers two distinct actions only: **Favourite selected** (`isFavorite: true` for every effective selected ID) and **Unfavourite selected** (`isFavorite: false` for every effective selected ID). There is no toggle-all action, so mixed selections are deterministic.
- Add a batch repository method in `lib/data/repositories/anime_repository.dart`:
  - `Future<AnimeBulkFavoriteResult> setAnimeFavorites({required Iterable<int> animeIds, required bool isFavorite})`.
  - Dedupe and sort IDs; empty input returns zero counts quickly.
  - Single `_guard` + `_db.transaction`:
    - Load existing rows for IDs (`id IN ids`); compute `missingIds` (silently skipped, not an error).
    - Update only existing rows whose `isFavorite` differs from the target, setting `isFavorite` and a common `updatedAt` timestamp; already-in-target rows are unchanged (so repeating the same action does not reorder "Recently edited" or rewrite timestamps).
    - Synchronize Default collection membership for all existing targeted rows (ensure Default exists/created as today, insert-or-ignore link when `isFavorite=true`, delete Default link when `isFavorite=false`), preserving existing `_syncDefaultCollectionMembership` semantics. Optimize by loading/creating the Default tab once inside the transaction rather than per row.
  - Return `AnimeBulkFavoriteResult { changedCount, unchangedCount, missingCount }`. Unexpected errors wrap in `PersistenceException` and roll back the whole transaction (no partial favourite state).
- Add service method in `lib/data/services/anime_management_service.dart`:
  - `Future<AnimeBulkFavoriteResult> setFavorites({required Iterable<int> animeIds, required bool isFavorite})` delegating to the repository; keep single `setFavorite` unchanged.
- Effects:
  - Favouriting adds Default Home membership for non-favourites; unfavouriting removes only Default membership and leaves custom Home collection memberships intact.
  - Watch progress, categories, episodes, posters, and original files are untouched.
  - On the Home Default/Favourites collection, unfavouriting makes items leave the visible list (stream update) — after success selection exits anyway. On custom Home collections, favourite/unfavourite changes only the favourite flag and Default membership while preserving active/custom collection memberships, so records remain visible in the active custom collection as favourite or non-favourite members. On Library, rows stay unless a filter hides them. Bulk Favourite/Unfavourite actions are exposed on Library, Home Default/Favourites, and every custom Home collection and always receive only effective visible selected IDs from the active surface's view.

### 5.2 UI feedback

- After successful service call, exit selection and show a snackbar with counts: e.g. Favourite -> `'$changedCount anime added to favourites.'` (or `'Selected anime were already favourites.'` when `changedCount == 0`), Unfavourite -> `'$changedCount anime removed from favourites.'` (or `'Selected anime were not favourites.'`); if `missingCount > 0`, append `' $missingCount selected anime were no longer available.'`. Tests assert DB state and presence of key snackbar outcomes rather than brittle pluralization.
- On `RepositoryException`/unexpected failure: keep selection, show `'Could not update the selected anime. Please try again.'`.
- Keys: `library-favourite-selected-button`, `library-unfavourite-selected-button`; `home-favourite-selected-button`, `home-unfavourite-selected-button` exist in the Home selection bar for every Home collection (Default/Favourites and each custom collection).

---

## 6. Bulk Deletion Design and Safety Guarantees

### 6.1 Service design (reuse existing deletion)

- Add `AnimeBulkDeleteResult { deletedCount, missingCount }` and `Future<AnimeBulkDeleteResult> deleteAnimes(Iterable<int> animeIds)` to `AnimeManagementService`:
  - Dedupe and sort IDs; loop calling the existing `deleteAnime(animeId)` for each ID.
  - Catch `AnimeNotFoundException` per ID, increment `missingCount`, continue.
  - Return `deletedCount` and `missingCount`.
  - Any other exception propagates (after whatever records were already deleted); the UI keeps selection, shows an error snackbar, and stream-driven pruning removes already-deleted IDs.
- Why loop the existing method: `deleteAnime` already captures season poster paths before cascade delete, deletes the DB row in a transaction with FK cascades, then removes the main and season managed poster files. Reusing it guarantees identical cleanup behavior to single deletion and respects Phase 7 season posters.
- Per-anime deletion only:
  1. `AnimeManagementService.deleteAnime` deletes the `anime` row (cascades `anime_category`, `anime_home_tab`, `episode`, `episode_group` and library-owned links).
  2. Deletes managed main poster via `ThumbnailStorageService.deletePoster(existing.thumbnailPath)`.
  3. Deletes each managed season poster path captured before deletion via `deletePoster`.
  4. `deletePoster` validates the relative path is inside `userdata/thumbnails/` (throws for anything else) and ignores missing files.
- `folderPath`, original video files, and any other user-owned media are never read, written, moved, renamed, or deleted by deletion. Only DB rows and managed poster files are touched.

### 6.2 Confirmation dialog

- New shared `showBulkDeleteAnimeDialog(context, int count)` in `lib/shared/widgets/bulk_delete_dialog.dart` returning `bool` (default false).
- Content must clearly state scope and safety, e.g.:
  - Title: `Delete selected anime?`
  - Body: `Remove $count selected anime from your library?`
  - `Only library entries and managed thumbnails are removed: anime records, watch progress, categories, Home collection memberships, episode and season grouping data, and the library's copied main and season poster thumbnails.`
  - `Your original anime folders and video files are never deleted, moved, renamed, or modified.`
  - `This cannot be undone.`
- Keys: dialog `bulk-delete-anime-dialog`, cancel `bulk-delete-cancel`, confirm `bulk-delete-confirm` labeled `Delete selected` with error styling.
- The dialog and service are used by the main Anime Library page and every Home collection (Default/Favourites and each custom collection), always with effective selected IDs from that surface's current visible view (Library `view.visible ∩ selection`, or active Home collection visible entries ∩ selection):
  - Library: `Delete selected` -> dialog -> `deleteAnimes(effectiveIds)` -> exit selection -> snackbar `'$deletedCount anime deleted from the library.'` (append skipped count if any).
  - Home Default/Favourites and custom collections: `Delete from Library` (`home-delete-selected-button`) -> same dialog -> same service -> exit selection -> snackbar `'$deletedCount anime deleted from the library.'`. Only effective visible selected anime of the active collection are passed; deleting a record removes its memberships across all Home collections via FK cascade as part of the existing deletion service.
  - Custom collections also expose the separate membership-only `Remove from this collection` action (Section 6.3), which never calls the deletion service. Existing `Remove from Home` flow with its own confirmation dialogs (unchanged for non-destructive membership removal / optional deletion) remains on Default/Favourites, and existing custom collection management is preserved.
- Nothing in the dialog or action deletes files by path derived from `folderPath` or video data.

### 6.3 Membership-only removal from the active custom collection

- Custom Home collections expose `Remove from this collection` (key `home-remove-from-collection-button`, neutral/default outline styling; distinct from the error-styled `Delete from Library`) on the selection bar while a custom collection tab is active. It is not shown on Default/Favourites.
- Handler `_removeSelectedFromCollection(activeCollection, effectiveIds)`:
  - Guards empty IDs or a Default collection; captures `ScaffoldMessenger` and sorted IDs before awaiting.
  - Calls the existing `HomeCollectionRepository.setCollectionMembership(animeIds: sortedIds, collectionId: activeCollection.id, assigned: false)` (which delegates to `applyCollectionChanges(animeIds: ..., removeCollectionIds: [activeCollection.id])`). No new repository/service method is added and no `AnimeManagementService.deleteAnime`/`deleteAnimes`, `HomeCollectionService.removeFromHome`, or `removeFromHomeMemberships` call is made.
  - On success: exit selection, show a count snackbar e.g. `'${ids.length} anime removed from ${activeCollection.name}.'`.
  - On failure: keep selection, show an error snackbar e.g. `'Could not remove the selected anime from this collection. Please try again.'`.
- Guaranteed effects: only `anime_home_tab` rows matching the selected IDs and the active custom collection ID are deleted. `anime` rows, `isFavorite`, `updatedAt`, watch progress, categories, episodes/season groups, other Home memberships (Default and other custom collections), managed main/season poster files, and original folders/video files are untouched. Non-selected and hidden/filtered-out anime in the active collection are untouched; selection must always be effective visible selected IDs only.
- Default/Favourites continues to use the existing `Remove from Home` (`home-remove-from-home-button`) flow (`showRemoveHomeDialog`/`showDeleteHomeDatabaseDialog` -> `HomeCollectionService.removeFromHome`), which is unchanged and separate from `Delete from Library`.

---

## 7. Proposed File-by-File Implementation Breakdown

### New files

| File | Purpose |
| --- | --- |
| `lib/shared/selection/anime_selection.dart` | `AnimeSelectionState`, `AnimeSelectionController`, `homeSelectionProvider`, `librarySelectionProvider`. |
| `lib/shared/widgets/anime_selection_bar.dart` | Presentational selection bar shell (count text + horizontally scrollable actions) reused by Home and Library selection bars. |
| `lib/shared/widgets/anime_query_toolbar.dart` | Provider-free search/sort/filter/count/active-chip toolbar with configurable keys and optional Library folder-refresh/unknown caption slots. |
| `lib/shared/widgets/anime_filter_dialog.dart` | Provider-free filter dialog body (categories Any/All, watch status, optional quick filters) with configurable keys. |
| `lib/shared/widgets/bulk_delete_dialog.dart` | Shared bulk delete confirmation dialog with safety wording and keys. |
| `lib/features/home/home_collections_query.dart` (optional helper) | Pure active-Home-collection view helper (Default/Favourites or any custom collection): filters `libraryEntries` strictly by `homeMembershipsProvider[animeId].contains(selectedCollectionId)`, then applies Home controls through `buildLibraryView`; prevents cross-collection leakage. |
| `lib/features/home/widgets/home_collection_toolbar.dart` | Thin Home wrapper binding Home collection query controller/sort/categories to the shared toolbar; used for Default/Favourites and every custom collection. |
| `lib/features/home/widgets/home_collection_filter_dialog.dart` | Thin Home wrapper binding Home filter controller/categories to the shared filter dialog (categories/status only) for all Home collections. |
| `lib/features/library/widgets/library_selection_bar.dart` | Library selection bar wrapping shared shell with Library action keys. |
| `docs/phase-8-plan.md` | This plan. |

### Modified files

| File | Changes |
| --- | --- |
| `lib/shared/widgets/anime_poster_card.dart` | Optional selection-checkbox key override (default preserves `home-card-checkbox-$id`); no change to existing selection visuals/semantics. |
| `lib/features/home/home_providers.dart` | Add `HomeCollectionFilterController`, `HomeCollectionSortController`, and `homeCollectionViewProvider` scoped to `selectedHomeCollectionProvider` (or call pure helper); existing collection/membership providers unchanged. |
| `lib/features/home/widgets/home_selection_bar.dart` | Render shared `AnimeSelectionBar`; add new callbacks/buttons (Select All, Clear Selection, Favourite, Unfavourite, Delete from Library) while retaining existing keys and Home-specific Add/Remove/Done actions; context-aware Remove button: `Remove from Home` (`home-remove-from-home-button`) on Default/Favourites and `Remove from this collection` (`home-remove-from-collection-button`, neutral outline style) on custom collections; `Delete from Library` label on `home-delete-selected-button`; no extra bulk actions. Rendered on every Home collection while selection mode is active. |
| `lib/features/home/home_page.dart` | Add Home collection controls sliver for Default/Favourites and every custom collection, active-collection-scoped no-results state; selection provider migration, pruning via the active-collection view listener for every Home collection, Select button/long-press entry, selection bar and bulk actions/dialog on Default/Favourites and custom collections; cards receive selection props on every collection while selecting and normal props otherwise; custom collections use membership-only `Remove from this collection` via `HomeCollectionRepository.setCollectionMembership`, reuse `showAssignCollectionsDialog` for `Add to collections`, and use the shared safe `Delete from Library` flow; tab switches always clear selection; keep existing custom collection tabs/dialogs/membership/removal behaviours and Escape. |
| `lib/features/library/library_providers.dart` | Add `libraryViewProvider` derived from entries/categories/filters/sort/folder availability (and selection provider import if not kept shared). |
| `lib/features/library/library_page.dart` | Use view provider; add selection mode state wiring, AppBar Select button, selection bar, card selection props, bulk actions/dialog, hide FAB in selection mode, pruning. |
| `lib/features/library/widgets/library_toolbar.dart` | Become thin wrapper around shared `AnimeQueryToolbar`, preserving all existing keys/text/behaviour and refresh/unknown-folder features. |
| `lib/features/library/widgets/library_filter_dialog.dart` | Become thin wrapper around shared `AnimeFilterDialog`, preserving all existing keys/text/quick-filter behaviour. |
| `lib/features/shell/app_shell.dart` | Convert to `ConsumerStatefulWidget`; exit both selection providers on destination selection before `goBranch`. |
| `lib/data/repositories/anime_repository.dart` | Add `AnimeBulkFavoriteResult` and `setAnimeFavorites` transaction helper; keep existing single methods and Phase 7 edits intact. |
| `lib/data/services/anime_management_service.dart` | Add `AnimeBulkFavoriteResult`/`AnimeBulkDeleteResult` re-export or service result types, `setFavorites`, `deleteAnimes`; keep `deleteAnime`, `setFavorite`, and season poster cleanup intact. |

### Explicitly unchanged

- No changes to `lib/data/db/tables.dart`, `lib/data/db/database.dart`, `lib/data/db/database.g.dart`, migrations, or `pubspec.yaml`/`pubspec.lock`.
- No changes to `HomeCollectionService`, `HomeCollectionRepository`, `home_collection_tabs.dart`, `collection_dialogs.dart`, existing Home Remove/Add flows, Continue Watching, `library_query.dart` logic (reused as-is), `library_models.dart` semantics, or `delete_anime_dialog.dart`. Existing custom collection functionality (create/rename/reorder/delete/membership assignment) is preserved unchanged. No new repository/service methods are required: custom membership removal reuses existing `HomeCollectionRepository.setCollectionMembership`/`applyCollectionChanges`.
- No changes to `settingsRepository` or persisted Library sort behaviour.
- Preserve all uncommitted Phase 7 edits/files (including `anime_repository.dart`, `anime_management_service.dart`, season poster tests/helpers).

### Tests to add/modify

- New: `test/shared/selection/anime_selection_controller_test.dart`, `test/features/home/home_collection_controls_test.dart` (controller/UI for Default/Favourites and all custom collections), `test/features/home/home_bulk_selection_test.dart` (Home selection on Default/Favourites and all custom collections: membership-only removal, add to collections, favourite/unfavourite, delete safety, pruning, tab switching), `test/features/library/library_bulk_selection_test.dart` (or extend `library_page_test.dart`).
- Modify: `test/data/services/anime_management_service_test.dart` (bulk favourite/delete tests), `test/features/home/home_collection_ui_test.dart` (update prior custom-tab selection-restriction assertions to the revised scope: custom tabs expose Select and normal mode, tab switch clears selection; retain all existing custom collection management assertions), `test/features/library/library_page_test.dart`, `test/features/library/anime_poster_card_test.dart` (checkbox key override/selection mode if not covered).

---

## 8. Automated Test Plan

### 8.1 Selection controller unit tests (`test/shared/selection/anime_selection_controller_test.dart`)

- Initial state inactive/empty; enterSelection leads active 0 selected; startSelectionWith selects only that ID.
- toggle selected adds/removes; clearSelection keeps mode active; exitSelection clears and deactivates; exit no-op when inactive.
- selectAll replaces selection with supplied visible IDs only (does not retain previously selected hidden IDs).
- retainVisible intersects selection and notifies only when changed; leaves mode active with empty set.
- Home and Library providers are independent instances (operating one does not change the other).

### 8.2 Data/service tests (`test/data/services/anime_management_service_test.dart`)

- `setFavorites` mixed selection with `true`: all become favourite, non-favourites updated (`updatedAt` bumped), already-favourites unchanged (no `updatedAt` change), all have Default membership; other anime/categories/posters untouched.
- `setFavorites` mixed selection with `false`: all become non-favourite, Default membership removed, custom Home collection membership preserved, `updatedAt` only for changed rows.
- Repeating same operation is idempotent (`changedCount == 0`, timestamps unchanged).
- Missing IDs skipped and counted (`missingCount`); empty input returns zeros.
- Transaction rollback on DB failure (e.g., trigger blocking update) leaves all states/memberships unchanged and returns `PersistenceException`.
- `deleteAnimes` deletes multiple anime, removes each main and season poster file, cascades category/Home/episode/season group rows, leaves original anime folder snapshot unchanged and source poster files untouched.
- `deleteAnimes` skips missing IDs with `missingCount`; error propagation on persistence failure (e.g., blocking delete trigger).
- Existing single-delete tests (main/season poster cleanup, missing thumbnail tolerance, DB failure keeps poster, folder untouched) continue passing unchanged.

### 8.3 Home collection controls tests (Default/Favourites and every custom collection)

- Toolbar appears for the Default/Favourites collection and for every custom Home collection that has entries; each active collection displays only anime belonging to its own memberships.
- Search filters by title within the active collection (case-insensitive substring; no matches shows `home-collection-no-results`; clear restores); entries from other Home collections never appear regardless of query/filter.
- Sort options change order within the active collection (title A-Z default, title Z-A, recently added, recently edited, episode count) and do not persist to settings or affect Library sort.
- Filter dialog: category any/all, watch status multi-select, deleted category ignored; combinations of search + status + categories; active chips and `home-clear-filters` clear filters while keeping query; `home-clear-search-and-filters` clears query+filters; applies identically to Default/Favourites and custom collections.
- Custom collection containing non-favourite anime is not implicitly filtered to favourites only by Home controls.
- Switching Home collection tabs re-derives entries exclusively from the newly selected collection's memberships; no stale/union entries from the previous collection; any active Home selection clears on tab switch and the newly active tab (Default/Favourites or custom) starts in normal mode with `home-select-button` visible and no selection bar/checkbox; existing empty states (`home-empty-default`, `home-empty-collection`) remain intact. Controls remain visible and functional on every custom collection tab (search/sort/filter are not restricted).
- Existing custom collection membership management continues to work and updates the active view under controls: create/rename/reorder/delete custom collections via the collection tabs menu/dialogs, assign/unassign anime via `Add to collections`/`AssignCollectionsDialog`, membership-only bulk `Remove from this collection`, and Remove from Home via the existing Default/Favourites selection flows and dialogs; search/sort/filter never mutate membership. No new membership-management UI is introduced for custom collections.
- Home controls do not change `libraryFilterControllerProvider`/`librarySortControllerProvider`, and Library controls do not change Home state.
- Existing Home tests (`home_collection_ui_test.dart`, `home_page_test.dart`) still pass, including all custom collection creation/menu/membership tests.

### 8.4 Home selection tests (Default/Favourites and every custom collection)

- Existing Default/Favourites selection tests remain green (Select button enters with `0 selected`, long press/right-click starts with card selected, Escape exits, Done exits, tab change clears). Update prior assertions that custom tabs hide `home-select-button`: the newly active custom tab now shows `home-select-button` in normal mode (no selection bar/checkbox until selection is entered).
- Selection is available on every Home collection: `home-select-button` is present on Default/Favourites and each custom collection; entering selection exposes `home-selection-count`, `home-select-all-button`, `home-clear-selection-button`, `home-favourite-selected-button`, `home-unfavourite-selected-button`, `home-delete-selected-button` (label `Delete from Library`), `home-add-to-collections-button`, and `home-selection-clear` (Done); cards use `home-card-checkbox-$id` and `home-anime-card-$id`; long-press/right-click/tap select/toggle only visible entries of the active collection; Select All and all bulk actions never include hidden/filtered-out or other-collection items.
- Context-specific Home actions: Default/Favourites shows `home-remove-from-home-button` and not `home-remove-from-collection-button`; custom collections show `home-remove-from-collection-button` (label `Remove from this collection`) and not `home-remove-from-home-button`; `home-delete-selected-button` is visible and distinctly labelled `Delete from Library` on both.
- Select All selects only visible filtered entries; Clear Selection keeps selection mode active with 0; search/filter changes prune hidden selected IDs and clearing a filter does not restore hidden selections; sorting preserves selection; count reflects visible selection; Escape/Done exit.
- Switching collection tabs: Default -> custom and custom -> Default (and custom -> custom) exit selection immediately; the newly active tab starts in normal mode with Select button visible, no selection bar/checkboxes, and no selected items carried over; cards in the newly active tab are normal (tap opens detail).
- Custom collection `Remove from this collection`: removes only membership of selected visible anime in the active custom collection via `HomeCollectionRepository.setCollectionMembership`; non-selected/hidden active-collection members, Default membership, other custom collection memberships, Library records, `isFavorite`, `updatedAt`, categories/episodes/seasons, managed main/season poster files, `SyncThumbnailStorage.deletedPaths`, original folder snapshot, and source poster files remain untouched; exits selection and shows a count snackbar on success; on failure (e.g. blocking `anime_home_tab` delete trigger) keeps selection and changes nothing.
- Custom collection `Add to collections`: reuses `showAssignCollectionsDialog` (Default excluded; active and other custom collections listed), can add selected visible anime to other collections while preserving active membership, exits selection on apply; cancel leaves memberships unchanged.
- Custom collection Favourite/Unfavourite: explicit/idempotent; Favourite sets favourite true and adds Default membership while preserving all custom memberships; Unfavourite sets favourite false and removes Default membership while preserving all custom memberships so records remain in the active custom collection; hidden/non-selected items excluded; failure keeps selection.
- Custom collection `Delete from Library`: shows shared dialog wording (only library entries + managed main/season posters removed; original folders/videos never deleted/moved/renamed/modified); cancel leaves DB/poster/folder untouched; confirm deletes selected records + managed main/season posters, cascades memberships in all collections, leaves non-selected custom members, original folder snapshot, and source posters untouched, and exits selection; clearly distinct from membership-only `Remove from this collection`.
- Mixed Favourite/Unfavourite and Delete from Library on Default/Favourites remain green (Favourite adds Default membership; Unfavourite removes Default membership while custom memberships remain; delete safety/cascade as above); existing Add to collections and Remove from Home flows/dialogs still work from the Default/Favourites bar.
- Custom collection management tests (create/rename/reorder/delete, assign/unassign via dialogs) remain green; sidebar switch to Anime and back exits Home selection and clears selected count; returning to Home starts in normal mode on whichever collection (Default or custom) was active.

### 8.5 Library selection tests

- AppBar Select button enters selection with `0 selected`; long press starts with card selected; Escape/Done exits.
- In selection mode card tap toggles selection without opening detail/edit; menu hidden; checkbox key `library-card-checkbox-$id`, selected border/semantics present; FAB hidden.
- Select All selects all currently filtered entries; Clear Selection keeps mode active; count updates.
- Search/filter change prunes selection; sort preserves it; change category/status/favourite quick filters hides and deselects hidden items; hidden items are never included in Delete/Unfavourite/Favourite calls.
- Mixed Favourite/Unfavourite sets all explicitly, exits selection on success; error keeps selection; missing/deleted record skipped.
- Delete selected shows shared dialog wording; cancel no changes; confirm removes DB records, category/home links, main and season posters, leaves original folder snapshot/source files untouched, exits selection; hidden filtered-out items remain.
- Single delete/edit/menu/card tap behaviour when selection mode is inactive unchanged.
- Switching sidebar to Home clears Library selection; returning shows normal mode.
- Existing `library_page_test.dart` and `library_query_test.dart` suites still pass with the extracted toolbar/filter dialog keys.

### 8.6 Card and dialog tests

- `anime_poster_card_test.dart`: selection mode tap calls toggle not open, menu hidden, checkbox semantics, custom checkbox key override, default key unchanged.
- Dialog test (via page or widget test): bulk delete dialog text clearly includes only library entries/managed thumbnails and original folders/video files untouched; cancel returns false; confirm returns true.

### 8.7 Regression suite

- Run `flutter test` (all existing + new tests) and `flutter analyze` after implementation; no code generation required.

---

## 9. Manual QA Checklist

Windows desktop run checklist:

1. Library page: enter/exit selection via Select button, long-press, right-click, Escape, Done; verify normal card tap opens detail when not selecting.
2. Library selection: Select All, Clear Selection, count; card checkbox, selected border, hidden overflow menu, hidden FAB; verify no extra bulk actions were added beyond the agreed set.
3. Library search/filter/sort while selecting: hidden selections are deselected; sorting keeps selection; filtered-out items are not affected by Favourite/Unfavourite/Delete.
4. Library mixed selection Favourite/Unfavourite: all selected end up in requested state; Default Home collection reflects changes; no unrelated anime changed; repeat action is harmless.
5. Library Delete selected: confirmation wording explicitly says only library entries and managed thumbnails are removed and original folders/videos remain untouched; cancel changes nothing; confirm removes DB records, category/Home links, main poster and season posters; verify original anime folder/video files are unchanged on disk.
6. Home collections (test Default/Favourites and at least two custom collections): for each selected collection, search by title, each sort option, watch-status and category filters (Any/All), combinations, active chips, Clear all, No-results clear, and empty collection states; verify only that collection's entries display and no entries from other collections leak in.
7. Home controls independence: set Library search/filter/sort, go Home and verify Home controls unchanged and vice versa; verify Home sort resets to Title A-Z after app restart (not persisted) while Library sort persists; set controls on one Home collection, switch to another and confirm the active collection view uses only its own memberships under Home state.
8. Custom collection management preservation: create/rename/reorder/delete custom collections, assign/unassign anime via AssignCollectionsDialog/Add to collections, membership-only Remove from this collection, Remove from Home; verify memberships update live in the active collection under active search/sort/filter and search/sort/filter never change membership.
9. Home Default/Favourites selection: verify Select All (visible only), Clear Selection, mixed Favourite/Unfavourite effects (Default membership changes, custom memberships preserved), Delete from Library safety wording/behaviour, existing Add to collections and Remove from Home flows, and that bulk actions never affect anime outside the Default/Favourites visible selection.
10. Home custom collection selection and bulk actions: open at least two custom collections containing distinct anime and verify the Select button, selection bar, card checkboxes, and long-press/right-click selection are available; verify individual select/deselect, Select All (visible only), Clear Selection, Favourite/Unfavourite (favourite flag and Default membership update while active/custom memberships stay intact and records remain in the custom collection), Add to collections (active membership preserved; existing membership workflow), Remove from this collection (removes only active custom collection membership; Library record, favourite status, other memberships, managed posters, and original files remain untouched; snackbar and exit selection), and Delete from Library (distinct label, shared safe confirmation, removes records and managed posters only; original folders/videos untouched). Verify Done/Escape exit, tab switching Default <-> custom and custom <-> custom clears selection and the newly active tab starts in normal mode with Select visible and no selection bar/checkboxes, and custom collection management (create/rename/reorder/delete, Add anime to collections, Remove from Home flows) still works.
11. Selection pruning: on Default/Favourites, any custom collection, or Library select items, type search or toggle filters reducing results, verify count/pruning; clear filters and confirm hidden items are not silently reselected; switch collection tabs and sidebar pages and verify selection clears and does not carry between collections/pages.
12. Deleted record handling: delete a selected anime elsewhere (detail/single delete) or simulate record removal, confirm selection count updates and no crash.
13. Narrow window layout (< 720 px) for Home controls/selection bar and Library controls/selection bar; verify horizontal scroll/wrap.
14. Keyboard/focus/semantics smoke check: Escape exits selection; Space/Enter on checkbox/semantics labels work as before.

---

## 10. Risks, Edge Cases, and Implementation Order

### 10.1 Risks and edge cases

- **Hidden selection deletion:** mitigated by storing explicit IDs, pruning to visible IDs on search/filter/data changes, computing effective IDs for all actions, and showing the confirmation count from effective IDs only.
- **Cross-page stale selection:** `indexedStack` keeps pages alive; mitigated by exiting both selection providers in `AppShell` on destination change.
- **Unfavourite changes Home visibility:** on Default/Favourites unfavourite removes Default membership, so items disappear from that collection; records that also belong to custom collections stay in those custom collections as non-favourite members. On custom collections, Favourite/Unfavourite updates only the favourite flag and Default membership while preserving all custom memberships, so records stay visible in the active custom collection. Bulk Favourite/Unfavourite exist on Library and every Home collection (Default/Favourites and custom). Selection exits on success; stream pruning handles errors/partial updates.
- **Bulk updatedAt side effects:** only changed rows bump `updatedAt`; repeated idempotent actions do not reorder "Recently edited".
- **Partial bulk delete failure:** looping per-anime `deleteAnime` means an unexpected persistence error mid-batch can leave earlier anime deleted. DB streams update the UI; selection is pruned to remaining existing entries; error message asks to retry. No files are touched except managed thumbnails of successfully deleted records.
- **Missing/deleted records during actions:** `AnimeNotFoundException` is skipped/counted, not treated as fatal.
- **Existing Home tests/keys:** preserve `home-select-button`, `home-selection-count`, `home-add-to-collections-button`, `home-remove-from-home-button`, `home-selection-clear` (Done), `home-card-checkbox-$id`, tab switching clears selection, and existing dialog flows. Update prior tests that assert custom collection tabs hide selection controls/Select button: custom tabs now expose selection in normal mode and a new `home-remove-from-collection-button` action; keep custom collection creation/membership tests unchanged. `home-delete-selected-button` uses the clearer label `Delete from Library`.
- **Toolbar/filter extraction regression risk:** preserve every Library key, label, narrowing breakpoint, quick-filter, refresh-folder, and unknown-folder caption behaviour; run existing Library tests before adding Home wrappers.
- **Card checkbox key coupling:** default key remains Home-specific; Library gets override key; no existing widget tests break.
- **Category deletion / stale filter IDs:** `buildLibraryView` already ignores category IDs not in `existingCategoryIds`; Home reuses this.
- **Selection mode 0 selected:** entering with Select button intentionally allows `0 selected`; `Select All` and Done remain available; action buttons disabled at 0.
- **Performance:** query/sort remains O(n) per control change; selection membership is O(1) via `Set`; grid uses `GridView.builder`/slivers so only visible cards build. Bulk favourite is one transaction (no N-transaction churn). Bulk delete is sequential per anime because poster cleanup is per anime; for very large selections this may emit multiple Drift stream updates and be slower — acceptable for Phase 8 and required to reuse safe cleanup; avoid launching parallel thumbnail/DB operations.
- **Home collection leakage:** entries must be gathered from memberships of the selected Home collection only; never fall back to all favourites/library entries or union collections. Use `memberships[animeId]?.contains(selectedCollectionId) == true`; add tests with multiple collections containing distinct anime.
- **Custom collection membership edge cases:** custom collections may contain non-favourite anime; Home controls must not apply an implicit favourites-only filter. Existing Add to collections / Remove from Home / collection dialogs remain untouched and drive memberships; deleting the active custom collection preserves existing selection/fallback behavior and must not leave stale entries in the view. Bulk membership changes from custom collections must use only the active collection's effective visible selected IDs and must leave non-selected/hidden members and other collection memberships untouched.
- **Membership removal vs Library deletion confusion:** mitigated by distinct labels, keys, styling, and code paths: `Remove from this collection` (`home-remove-from-collection-button`, neutral outline style) deletes only active custom `anime_home_tab` links via `HomeCollectionRepository.setCollectionMembership` and never touches Library records, favourite flags, `updatedAt`, posters, or files; `Delete from Library` (`home-delete-selected-button`, error style + shared confirmation dialog) deletes library records and managed posters via `AnimeManagementService.deleteAnimes` with cascade and safe cleanup, never touching original folders/video files.
- **Home filter state across tabs:** Home query/filter/sort is retained across Home collection tabs and re-applied only to the newly selected collection's own entries; if a tab's collection is empty the toolbar is hidden and existing empty state shows; selection always clears on tab switch and the newly active tab (Default or custom) starts in normal mode with Select available.
- **Original file safety:** deletion services only ever delete managed thumbnail paths under `userdata/thumbnails/`; never derive filesystem paths from `folderPath` or video files; confirmation wording must make this explicit.

### 10.2 Implementation order

1. **Shared selection foundation:** add `AnimeSelectionState`/`AnimeSelectionController` and both providers + unit tests.
2. **Data/service bulk operations:** add `AnimeRepository.setAnimeFavorites`, service `setFavorites`/`deleteAnimes` and result types; add focused data/service tests (preserve all Phase 7 tests).
3. **Shared UI primitives:** add shared selection bar, query toolbar, filter dialog, bulk delete dialog; parameterize `AnimePosterCard` checkbox key; refactor `LibraryToolbar`/`LibraryFilterDialog` into thin wrappers with no behavior changes and verify existing Library/Home/card tests pass unchanged.
4. **Home collection controls (Default/Favourites and all custom collections):** add Home collection filter/sort controllers and active-collection view provider; wire toolbar/filter dialog/no-results/chips for every collection; write controller/UI tests covering multi-collection isolation, membership updates, and independence from Library.
5. **Home selection migration and extensions for all collections:** migrate Home to `homeSelectionProvider` and enable selection entry/state/actions on Default/Favourites and every custom collection; attach pruning via the active-collection view listener for every collection; add Select All/Clear Selection/Favourite/Unfavourite/Delete from Library actions and shared dialog scoped to the active collection's visible entries; keep `Remove from Home` on Default/Favourites and add membership-only `Remove from this collection` on custom collections via `HomeCollectionRepository.setCollectionMembership`; reuse `showAssignCollectionsDialog` for `Add to collections` on custom collections; ensure tab switches clear selection and the newly active tab starts in normal mode with Select visible; update/add Home tests for custom selection and every bulk action.
6. **Library selection:** add `libraryViewProvider` (if not already), selection wiring on LibraryPage (AppBar Select, selection bar, card props, FAB hiding, bulk actions/dialog, pruning); add Library selection tests.
7. **Cross-page and navigation safety:** convert `AppShell` to consumer and clear selections on destination changes; add navigation/pruning/edge-case tests.
8. **Verification:** run targeted tests, full `flutter test`, `flutter analyze`, `git diff --check`; manual QA checklist; review git diff to confirm only intended Phase 8 files plus preserved Phase 7 work.

---

## 11. Dependencies and Database Migrations

- **No database migrations required.** Schema v4 already has every column/relationship needed:
  - Home collections (Default/Favourites and every custom collection) search/sort/filter: `anime.title`, `anime.watch_status`, `anime_category.category_id`, `anime.created_at`, `anime.updated_at`, `anime.episode_total` (and existing `video_count` if ever needed by engine), `anime.is_favorite` and `anime_home_tab`/`home_tab` for active collection membership/scoping.
  - Favourite/unfavourite: `anime.is_favorite`, `anime.updated_at`, `anime_home_tab` Default membership; all already updated transactionally.
  - Bulk deletion and thumbnail cleanup: existing `anime`, cascade-linked tables, `episode_group.thumbnail_path`, and managed `thumbnails/` storage; existing service handles all.
  - Membership-only removal from a custom collection: existing `anime_home_tab` links via `HomeCollectionRepository.setCollectionMembership`/`applyCollectionChanges`; no schema change or new repository/service methods required.
- **No new dependencies** in `pubspec.yaml`; only existing Flutter/Material, Riverpod, Drift, path, and helper packages are used.
- **No code generation** needed (no changes to Drift table definitions, so `database.g.dart` must not be regenerated).
- No settings changes: Home sort is session-only; Library sort persistence remains unchanged.

---

## 12. Acceptance Criteria

- [ ] Home page search by title, all five existing sort options, watch-status filter, category filter with Any/All, combinations of all controls, active-filter chips, clear-filters/clear-search-and-filters, and a no-results state with clear action work for **every** Home collection (Default/Favourites and every custom collection).
- [ ] When a Home collection is selected, its controls operate only on that collection's anime entries; entries belonging to other collections never appear or become selectable/actionable from the active collection.
- [ ] Home controls are independent of Library controls (separate state; Home sort is not persisted or shared with Library sort); existing custom collection functionality including create/rename/reorder/delete and membership assignment/removal remains unchanged; existing Home empty states and Continue Watching remain unchanged.
- [ ] Bulk selection is available on the main Anime Library page, the Home Default/Favourites collection, and every custom Home collection; each supports entering/exiting selection mode (Select button + long press/right-click + Escape/Done), individual select/deselect, Select All (visible only), Clear Selection, and displays the visible selected count; the agreed bulk-action set is unchanged with no extra actions added or removed.
- [ ] Custom Home collections support selection and all bulk actions: individual select/deselect, Select All (visible only), Clear Selection, Favourite selected, Unfavourite selected, Delete from Library (shared safe confirmation), Add to collections (reusing the existing collection-management dialog), Remove from this collection (membership-only, distinct from Delete from Library), and Done/exit selection; their search/sort/filter controls remain available.
- [ ] Switching Home collections enters/exits selection correctly: any active selection clears on tab switch (Default <-> custom or custom <-> custom), and the newly active tab starts in normal mode with the Select button visible and no selected items, selection bar, or checkboxes.
- [ ] On Home (Default/Favourites or any custom collection), selection and bulk actions operate only on the active collection's visible selected entries; `Remove from this collection` removes only membership in the active custom collection and never affects non-selected/hidden members, other memberships, Library records, favourite status, `updatedAt`, managed posters, or original files; on Library they operate only on visible selected Library entries; anime in other collections or hidden/filtered-out items are never included.
- [ ] Library and all Home collections provide explicit Favourite selected and Unfavourite selected actions that set all effective selected anime to the requested state idempotently, handle mixed selections and missing records, update Default memberships correctly, keep custom collection memberships intact (custom-collection items stay visible in those collections), and never include hidden/non-selected items.
- [ ] Library and all Home collections provide Delete from Library with a shared confirmation dialog that clearly states only library entries (records, watch progress, categories, Home membership, episode/season grouping) and managed main/season poster thumbnails are removed, and original anime folders/video files are never deleted, moved, renamed, or modified; on custom collections it is clearly distinct from the separate membership-only Remove from this collection action.
- [ ] Bulk deletion reuses `AnimeManagementService.deleteAnime` cleanup (DB cascade + managed main/season poster deletion), leaves original folders and media files untouched, handles missing/deleted records safely, and is never used by `Remove from this collection`.
- [ ] Selection is stored explicitly, pruned when search/filters/data change, uses only visible selected IDs for actions and confirmation counts, clears on Home collection tab changes and sidebar page switches, and never acts on hidden/unexpected or other-collection items.
- [ ] Normal card interactions (tap open, edit/delete menu, hover, semantics) remain unchanged when selection mode is inactive; selection mode card taps toggle and menus are hidden; Library FAB is hidden while selecting.
- [ ] Existing Home/selection/library tests continue to pass (including all keys, custom collection flows, and dialog flows); new automated tests cover selection controller, bulk favourite/delete services, Home controls on Default and every custom collection, multi-collection isolation, membership updates, Library and Home (Default/Favourites and every custom) selection, custom individual select/Select All/Clear/Add to collections/Remove from this collection/Favourite/Unfavourite/Delete from Library, membership-only removal preserving other data, tab switching, pruning, cross-page clearing, hidden-item safety, and deletion wording/safety.
- [ ] `flutter test`, `flutter analyze`, and `git diff --check` pass; no database migrations, pubspec changes, code generation, or unrelated Library redesigns; Phase 7 uncommitted work is completely preserved.
