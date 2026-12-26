# Phase 9 Plan — UI, Appearance, and Presentation Polish

Planning-only document. No implementation has been done for this phase. Phase 7
and Phase 8 work (season posters, Home collection controls, bulk operations,
and the Library Escape-focus fix) must remain untouched.

**Implementation sequence:** Phase 9 must be implemented completely, including
its automated verification and manual QA, before any Phase 10 work begins.

## 1. Current Architecture Findings

### Settings and persistence

- Preferences are stored as string key/value rows in the existing `setting`
  table through `SettingsRepository` (`lib/data/repositories/settings_repository.dart`).
  Keys are declared in `SettingKeys`; typed getters/setters normalize and clamp
  values and wrap failures in `PersistenceException`.
- `AppBootstrap` (`lib/core/bootstrap/app_bootstrap.dart`) reads initial
  `themeMode`, `librarySort`, `useWindowsAccent`, and `checkFoldersAtStartup`
  before the shell renders, avoiding startup flashes. New appearance
  preferences follow the same pattern and require **no Drift schema migration**
  (schema stays v4).
- `LibrarySortController` and `ThemeModeController` are Riverpod `Notifier`s
  that apply state optimistically, persist, and revert on failure. A plain
  optimistic controller is not sufficient when writes can complete out of
  order (for example, rapidly changing a palette or font while a previous
  SQLite write is still in flight); Phase 9 adds an explicit write-ordering
  safeguard for its new preference controllers (section 3.5). `ThemeModeController`
  itself is not modified by Phase 9.
- Preferences remain independent keys in the existing `setting` table. A new
  palette or font controller writes only its own key(s); it does not rewrite
  `theme_mode`, `use_windows_accent`, the other palette key, or unrelated
  settings.
- No `shared_preferences`; all user data stays under `userdata/` via the
  existing database.

### Theme

- `lib/core/theme/app_theme.dart` exposes `AppTheme.light({seedColor})` and
  `AppTheme.dark({seedColor})`. Both call `ColorScheme.fromSeed` and then
  override fixed surface tokens:
  - Light (Porcelain): `surface` `#F7F5F0`, `surfaceContainerLowest`
    `#FFFFFFFF`, `surfaceContainerLow` `#F2EFE9`, `surfaceContainer`
    `#ECE8E1`, `surfaceContainerHigh` `#E6E1D9`,
    `surfaceContainerHighest` `#E0DAD1`. Light does **not** override
    `outlineVariant`, so that token remains seed-derived.
  - Dark (AMOLED): `surface` and `surfaceContainerLowest` `#000000`,
    `surfaceContainerLow` `#0A0A0A`, `surfaceContainer` `#101010`,
    `surfaceContainerHigh` `#161616`, `surfaceContainerHighest` `#1D1D1D`,
    `outlineVariant` `#2A2A2A`.
- `AppTheme.seedColor` is cyan `#00BCD4`. `lib/app.dart` currently passes a
  single seed to both themes; it uses the Windows accent color when
  `useWindowsAccent` is enabled, otherwise the default seed. The standalone
  loading/error themes also use defaults.
- `lib/core/theme/windows_accent_color.dart` reads the Win32
  `COLOR_HIGHLIGHT` color through an injectable service.
- There are no hard-coded per-screen accent colors to migrate; Material
  components already read `Theme.of(context).colorScheme`.
- Existing theme tests assert exact AMOLED/Porcelain surface values and the
  current cyan default; these fixed tokens must remain identical for every
  palette. (`outlineVariant` is fixed only in dark; in light it is generated
  from the seed and may legitimately vary.)

### Typography, assets, and licenses

- `pubspec.yaml` has no `fonts:` section and no bundled fonts. The app uses the
  platform default (Segoe UI on Windows). `ThemeData` does not set
  `fontFamily` or `fontFamilyFallback`; `AppTheme._buildTheme` sets neither.
- Text generally inherits from `ThemeData`; poster cards and player overlays
  use local `TextStyle` constants for color/weight but merge with the ambient
  default text style, so a theme-level family propagates to them.
- The About page (`lib/features/more/about_page.dart`) currently shows the
  version, data folder, and description; it has no license entry point.
  `main.dart` does not register any custom license texts. Flutter's
  `showLicensePage` / `LicenseRegistry` provide the built-in license interface
  once license entries are registered.
- Font sources, family names, available weights, and OFL 1.1 texts were
  verified against official upstream distributions before specifying them
  (section 5). Static TTF files are used rather than variable fonts for
  predictable weight matching on Windows.

### Selection bars and page-owned selection

- `AnimeSelectionBar` (`lib/shared/widgets/anime_selection_bar.dart`) renders a
  selected-count label and a **horizontally scrolling `SingleChildScrollView`
  + `Row`**. At narrower windows actions scroll beyond the right edge and are
  effectively inaccessible.
- `AppLayout.narrowBreakpoint = 720` (`lib/core/theme/app_layout.dart`) is the
  existing breakpoint used for the responsive bar threshold.
- `HomeSelectionBar` (`lib/features/home/widgets/home_selection_bar.dart`)
  supplies, in this order: Add to collections, Remove from Home / Remove from
  this collection (context-dependent key), Done, Select All, Clear Selection,
  Favourite selected, Unfavourite selected, Delete from Library. Default and
  Favourites collections show `Remove from Home`
  (`home-remove-from-home-button`); custom collections show
  `Remove from this collection` (`home-remove-from-collection-button`).
- `LibrarySelectionBar`
  (`lib/features/library/widgets/library_selection_bar.dart`) supplies, in this
  order: Select All, Clear Selection, Favourite selected, Unfavourite selected,
  Delete selected, Done.
- All controls carry stable keys (`home-add-to-collections-button`,
  `home-remove-from-home-button`, `home-remove-from-collection-button`,
  `home-selection-clear`, `home-select-all-button`,
  `home-clear-selection-button`, `home-favourite-selected-button`,
  `home-unfavourite-selected-button`, `home-delete-selected-button`,
  `library-select-all-button`, `library-clear-selection-button`,
  `library-favourite-selected-button`, `library-unfavourite-selected-button`,
  `library-delete-selected-button`, `library-selection-done`,
  `home-selection-count`, `library-selection-count`) and page-specific
  enabled/disabled logic and callbacks.
- Selection state, callbacks, bulk dialogs, and Escape handling are owned by
  `HomePage`/`HomeSelection` and `LibraryPage`/Library selection providers
  respectively; the bars are purely presentational. `AnimePosterCard`, Home's
  and Library's grids, `AnimeQueryToolbar`, and the page layouts stay unchanged
  in Phase 9. No shared selection state is introduced between Home and
  Library.

### Episode badges

- `episodeBadgeLabel` in
  `lib/features/anime_detail/episode_list_controller.dart` returns `E01`,
  `E12`, `E2.5` and is used by:
  - `lib/features/anime_detail/widgets/episode_section.dart` for the row badge
    keyed `episode-badge-<episodeId>`.
  - `lib/features/player/player_page.dart` for the player subtitle
    (`Main · E02 – episode02.mp4`).
- Episode number parsing, grouping, sorting, `episodeNumber` storage, and
  detection live elsewhere and must not change.

### Settings and More pages

- `SettingsPage` (`lib/features/settings/settings_page.dart`) has an
  Appearance card containing a `ThemeMode` `SegmentedButton` and the
  `setting-accent-color` switch. It has no palette or font selectors.
- `MorePage` has cards for Categories, Statistics, Backup & restore, Settings,
  and About.

## 2. Confirmed Scope and Exclusions

### In scope

1. Responsive bulk-selection action bars on Home and Anime Library: at widths
   `>= 720px` show the selection count and wrapping icon-plus-label actions; at
   widths `< 720px` show the count and compact icon buttons with tooltips and
   accessible semantics. No horizontal scrolling; every action stays reachable
   at all window widths, with no clipping. All existing action keys, label
   strings, callbacks, disabled states, and action ordering are preserved.
   Existing page-owned selection state and callbacks (including Home's
   Default/Favourites vs custom-collection distinction) are untouched.
2. Episode badge presentation: remove only the `E` prefix (`01`, `02`, `13`,
   `14`; fractional `2.5`; 100 stays `100`).
3. Appearance color customization: ten accent palettes with independent dark
   and light selections using Material 3 `ColorScheme.fromSeed` on top of the
   unchanged fixed AMOLED and Porcelain surfaces; persisted across restarts;
   theme mode and system-follow behavior unchanged.
4. Font selection: System default (existing platform font), bundled JetBrains
   Mono, Inter, IBM Plex Sans, Atkinson Hyperlegible, and Noto Sans; applied
   globally through Material theme typography; persisted; safe fallback; font
   licenses accessible through the About/license interface.

### Exclusions (explicitly removed from Phase 9)

- **No display modes:** no Compact Grid, Comfortable Grid, Cover-only Grid, or
  List mode. These features will be implemented separately in the future.
- **No grid-size customization:** no 1–7 slider or per-page card-count
  settings on Home or Anime Library.
- **No display/grid preference state:** no display-mode or grid-size
  controllers, providers, setting keys, bootstrap fields, or repository
  methods.
- **No `AnimeListRow`, no shared card-parts extraction, no display-mode-aware
  loading skeletons, and no Home/Library page or toolbar layout integration.**
  Existing Home and Library layouts and `AnimePosterCard` rendering stay
  unchanged.
- No changes to episode detection, parsing, ordering, grouping, season
  numbering, or episode DB rows.
- No changes to season-poster behavior; Home/Library cards continue to show
  the main poster; detail-page season posters are untouched.
- No new Drift tables/columns/migrations, no backup format changes, and no
  new third-party packages.
- No changes to Home/Library query, filter, sort, or selection semantics, card
  rendering, or shared selection state between pages.
- No redesign of unrelated Settings sections, the player, or the shell.
- No non-Windows platform work.

## 3. Proposed Architecture and State Ownership

### 3.1 Responsive selection bar

- Replace the horizontal scroll view in `AnimeSelectionBar` with a responsive
  `LayoutBuilder` layout:
  - Actions become structured data (`AnimeSelectionAction`: `key`, `label`,
    `icon`, `onPressed`, `isEnabled`, `tone` normal/destructive). Page-specific
    bars keep building their existing action lists in the same order and keep
    their existing callbacks and enabled rules; the shared widget renders
    them. The existing action `label` strings are preserved verbatim.
  - **Wide layout** (`maxWidth >= AppLayout.narrowBreakpoint`, i.e. `>= 720`
    logical pixels): selection count label followed by a `Wrap(spacing: 8,
    runSpacing: 8)` of icon-plus-label buttons using the existing labels. The
    count never scrolls away; rows wrap naturally so all actions remain on
    screen from 720px upward and at ~900×600/1280×900.
  - **Compact layout** (`< 720` logical pixels): selection count plus compact
    icon buttons (`IconButton.filledTonal` / `IconButton.outlined` /
    `IconButton` for Done) in a `Wrap`. Each compact button uses the existing
    action label as its `Tooltip` message and accessible semantic label
    (`Semantics(button: true, label: <existing label>, enabled: ...)` or an
    equivalent that does not duplicate announcements) while preserving the
    existing `key` on the interactive `IconButton` so finders and
    interactions keep working. Tooltips must be present for every action,
    including Done and destructive actions. Disabled actions remain disabled
    and expose their disabled state.
  - **No horizontal scrolling / no `SingleChildScrollView`** at either width;
    the bar wraps and grows vertically. Home renders the bar in a
    `SliverToBoxAdapter`; Library renders it above the `Expanded` grid, so
    vertical growth only reduces grid height.
  - All existing action keys, label strings, callbacks, disabled states, and
    ordering are preserved exactly. Home keeps the Default/Favourites
    (`home-remove-from-home-button`, "Remove from Home") vs custom collection
    (`home-remove-from-collection-button`, "Remove from this collection")
    distinction.
  - Selection behavior itself is unchanged: long-press/checkbox/card
    selection, `HomeSelection`/Library selection providers, dialogs, and
    Escape handling stay page-owned. No shared selection state is introduced
    between Home and Library. Only the bar's internal layout changes.
- Button order stays as today; destructive actions keep `colorScheme.error`
  foreground treatment. Home's existing button icons are carried into the
  structured action model; actions that currently have no icon gain an
  appropriate icon for the compact layout (and may show it with the label in
  wide mode).
- Accessibility checks/tests: compact buttons expose their existing label via
  tooltip and semantics, have an adequate tap target, remain keyboard-focusable
  in the same order, and announce disabled state; wide buttons keep readable
  text labels.

### 3.2 Episode badge label

- Update `episodeBadgeLabel` to remove the leading `E` only:
  - Whole number: `number.toStringAsFixed(0).padLeft(2, '0')` → `01`, `02`,
    `13`, `14`, `100`.
  - Fractional: `formatEpisodeNumber(number)` → `2.5`, `7.25`.
  - `null` remains `null`.
- Keep the function name and signature to minimize churn. Update its doc
  comment and tests.
- Because the helper is shared, the player subtitle becomes
  `Main · 02 – episode02.mp4`. This is a presentation consistency decision
  (same episode identity, no data change); only the affected test expectation
  is updated. No separate player formatting is introduced.

### 3.3 Color palettes

- New `AppPalette` enum in `lib/core/theme/app_palette.dart`, serialized by
  stable id, with label and seed:

  | Palette | Id | Seed |
  | --- | --- | --- |
  | Default | `default` | `#00BCD4` (existing app cyan; preserves current look) |
  | White | `white` | `#FFFFFF` (neutral Material tones; surfaces stay porcelain/AMOLED) |
  | Cyan | `cyan` | `#0097A7` (deeper cyan, distinct from Default) |
  | Purple | `purple` | `#6750A4` (Material baseline, matches spec) |
  | Orange | `orange` | `#FB8C00` |
  | Blue | `blue` | `#2196F3` |
  | Green | `green` | `#4CAF50` |
  | Rose | `rose` | `#E91E63` |
  | Red | `red` | `#F44336` |
  | Yellow | `yellow` | `#FBC02D` |

- `AppTheme.light` / `AppTheme.dark` keep their current surface overrides
  unchanged, so **AMOLED black and porcelain backgrounds never change**:
  - Porcelain light overrides `surface` and the five `surfaceContainer*`
    roles with the exact values in section 1; light `outlineVariant` is not
    overridden and remains derived from the seed.
  - AMOLED dark overrides `surface`, the five `surfaceContainer*` roles, and
    `outlineVariant` with the exact values in section 1.
  - Only Material accent/scheme roles derive from the seed; no pure-white
    light surfaces and no bright dark surfaces are introduced.
- Independent selections and seed choice per mode:
  - `ThemePaletteSelection` stores `{AppPalette light, AppPalette dark}`
    independently; changing one never changes the other.
  - `useWindowsAccent == true` and a non-null Windows accent is available:
    the Windows accent overrides the seed for **both** modes (current
    behavior). Stored dark/light palette keys are left untouched and become
    effective again when the toggle is turned off (or the accent is null).
  - Otherwise light uses `light.seed` and dark uses `dark.seed`; `app.dart`
    passes the respective seed to `AppTheme.light`/`AppTheme.dark` so
    switching theme mode uses that mode's palette.
  - Because the ten choices have independent dark/light selections, the
    persisted model stores two palette ids (`light_palette`, `dark_palette`),
    not one shared palette.
- Foreground/background contrast safeguard:
  - Because `ColorScheme.fromSeed` generates paired roles per brightness, the
    plan requires verifying the **actual generated foreground/background
    pairs** used by the app, not just seed colors: `primary`/`onPrimary`,
    `primaryContainer`/`onPrimaryContainer`, `secondary`/`onSecondary`,
    `secondaryContainer`/`onSecondaryContainer`, `tertiary`/`onTertiary`,
    `surface`/`onSurface`, `surfaceContainerLow`/`onSurface`,
    `surfaceContainer`/`onSurface`, `surfaceContainerHigh`/`onSurface`,
    `surfaceContainerHigh`/`onSurfaceVariant`, `surfaceContainerHighest`/
    `onSurfaceVariant`, `error`/`onError`, and `errorContainer`/
    `onErrorContainer` for every one of the 10 palettes in both light and
    dark modes.
  - Normal-text role pairs must meet WCAG AA (≥ 4.5:1) and large/UI/icon
    pairs ≥ 3:1. If a generated pair fails for any palette (for example the
    near-neutral White seed or bright Yellow seed), the palette must be
    corrected at the seed/scheme level (choose a better seed or apply a
    Material `ColorScheme` role adjustment in `AppTheme`) while keeping fixed
    surfaces untouched; do not accept failing palettes.
  - Cards, dialogs, buttons, chips, inputs, selection outlines, and destructive
    actions all read from the same `ColorScheme`; no screen hard-codes accent
    colors. Add an automated contrast test over all palette × mode pairs and
    verify the fixed surface tokens (light: six Porcelain tokens; dark: six
    AMOLED surface tokens plus `outlineVariant`) are identical for every
    palette. Light `outlineVariant` is seed-derived and is intentionally not
    part of the fixed-token assertion.
- State ownership:
  - `ThemeModeController` (existing) keeps owning `ThemeMode`, persistence,
    and system-follow behavior; Phase 9 does not modify it.
  - New `ThemePaletteController extends Notifier<ThemePaletteSelection>`
    (`{AppPalette light, AppPalette dark}`) in
    `lib/core/theme/theme_palette_controller.dart`, initialized from
    `AppBootstrap.initialLightPalette` / `initialDarkPalette`.
    `setLightPalette` writes only `light_palette`; `setDarkPalette` writes only
    `dark_palette`; each uses its own serialized write queue/version guard
    (section 3.5) so the two selections are independent and one write/failure
    cannot block, overwrite, or revert the other.
  - `appSettingsProvider` keeps owning `useWindowsAccent`; `app.dart` composes
    the final seeds. Toggling Windows accent does not rewrite palette keys.
- Settings UI (`Appearance` card):
  - Two palette pickers: "Dark palette" and "Light palette", each using a
    Material dropdown/menu with color swatch dot + label; keys
    `setting-dark-palette`, `setting-light-palette`. Selection updates
    immediately and persists. Palette labels match the table above.
  - When Windows accent is enabled, the pickers are disabled with helper text
    "Windows accent color overrides palette selections while enabled." Stored
    selections remain intact; existing theme mode segmented control and
    accent switch keep their keys and behavior.

### 3.4 Font selection

- New catalog in `lib/core/theme/app_font.dart`. The following files, family
  names, available upright weights, and licenses were verified against the
  official upstream distributions (Google Fonts metadata, JetBrains Mono repo,
  IBM Plex repo, Noto fonts repo); static TTF files are bundled rather than
  variable fonts so weight matching is deterministic on Windows:

  | Choice | Id | Family name | Bundled upright files (weights) | License source |
  | --- | --- | --- | --- | --- |
  | System default | `system` | — (`fontFamily = null`) | none | — |
  | JetBrains Mono | `jetbrains_mono` | `JetBrains Mono` | `JetBrainsMono-Regular.ttf` (400), `JetBrainsMono-Medium.ttf` (500), `JetBrainsMono-SemiBold.ttf` (600), `JetBrainsMono-Bold.ttf` (700) | `OFL.txt` (SIL OFL 1.1) |
  | Inter | `inter` | `Inter` | `Inter-Regular.ttf` (400), `Inter-Medium.ttf` (500), `Inter-SemiBold.ttf` (600), `Inter-Bold.ttf` (700) from the official Inter release archive (the repo itself distributes the variable `Inter[opsz,wght].ttf`; the static set includes these weights) | `LICENSE.txt` (SIL OFL 1.1) |
  | IBM Plex Sans | `ibm_plex_sans` | `IBM Plex Sans` | `IBMPlexSans-Regular.ttf` (400), `IBMPlexSans-Medium.ttf` (500), `IBMPlexSans-SemiBold.ttf` (600), `IBMPlexSans-Bold.ttf` (700) | `license.txt` (SIL OFL 1.1, Reserved Font Name "Plex") |
  | Atkinson Hyperlegible | `atkinson_hyperlegible` | `Atkinson Hyperlegible` | `AtkinsonHyperlegible-Regular.ttf` (400), `AtkinsonHyperlegible-Bold.ttf` (700) only; upstream has no upright Medium/SemiBold (italics are not bundled) | `OFL.txt` (SIL OFL 1.1) |
  | Noto Sans | `noto_sans` | `Noto Sans` | `NotoSans-Regular.ttf` (400), `NotoSans-Medium.ttf` (500), `NotoSans-SemiBold.ttf` (600), `NotoSans-Bold.ttf` (700) from Noto's static `unhinted/ttf` set (Google Fonts repo distributes variable `NotoSans[wdth,wght].ttf`) | `OFL.txt` (SIL OFL 1.1) |

  - Do not substitute "Atkinson Hyperlegible Next" (a different newer family) for
    the requested "Atkinson Hyperlegible". Do not invent weights a family does
    not ship; the catalog and `pubspec.yaml` declare only the verified
    files/weights above (Atkinson declares 400 and 700; Material text weights
    map to the nearest available weight).
  - Each catalog entry carries `id`, `label`, `family` (the exact
    `pubspec.yaml` family name), `fonts` metadata (asset path + weight) mirrored
    in `pubspec.yaml`, `licenseAsset` path, and a fallback chain
    `['Segoe UI', 'Arial']`. Only catalog ids are accepted; unknown persisted
    values fall back to `system`.
- Application:
  - **System default** restores the platform's normal default behavior:
    `AppTheme.light/dark` receive `fontFamily: null` and
    `fontFamilyFallback: null` (no fallback override), matching today's
    `ThemeData` exactly.
  - Any bundled font sets `ThemeData(fontFamily: family, fontFamilyFallback:
    const ['Segoe UI', 'Arial'])` so every Material text style inherits the
    selection; explicit overlay/card `TextStyle`s still merge with the ambient
    default style. libmpv-rendered video subtitles are outside Flutter
    typography and are explicitly out of scope.
  - Fonts are compiled into the asset bundle so offline availability is
    deterministic; there is no runtime download. Fallback covers missing
    glyphs and an unresolvable family (the engine falls back to the platform
    font instead of throwing).
- State ownership: new `AppFontController extends Notifier<AppFont>` in
  `lib/core/theme/font_controller.dart`, initialized from
  `AppBootstrap.initialFont`, with `setFont` writing only `app_font` through
  its own serialized write queue/version guard (section 3.5). Key: `app_font`.
- Settings UI: Appearance card adds a "Font" selector (label + dropdown key
  `setting-font-family`) listing all six choices (System default plus the five
  bundled families) and a **font preview** line key `setting-font-preview`
  rendered immediately in the selected font (using the same system-default vs
  family+fallback resolution as the theme), with sample text such as
  "The quick brown fox jumps over the lazy dog. 0123456789". The persisted
  value is applied globally immediately; the preview has no separate
  persistence.
- **Font licenses accessible through the About/license interface:**
  - Bundle each font's upstream SIL OFL 1.1 license file as an asset under
    `assets/fonts/licenses/<family>-OFL.txt`, preserving the upstream
    copyright and reserved-font-name notices exactly.
  - New `lib/core/theme/font_licenses.dart` registers each bundled font with
    `LicenseRegistry.addLicense(() async* { ... })`, loading the license asset
    text with `rootBundle.loadString` and emitting a `LicenseEntryWithLineBreaks`
    with the font family name as package and the OFL text. Registration is
    idempotent and invoked from `main.dart` before `runApp` (and in test setup
    as needed).
  - `AboutPage` (`lib/features/more/about_page.dart`) gains an "Open source
    licenses" row/button keyed `about-licenses` that calls
    `showLicensePage(context: context, applicationName: 'Anime Library',
    applicationVersion: version)`. The built-in license page lists app/package
    licenses and the bundled OFL entries offline. Add a widget test navigating
    About → Open source licenses and finding every bundled font's license
    entry/text (JetBrains Mono, Inter, IBM Plex Sans, Atkinson Hyperlegible,
    Noto Sans).

### 3.5 Stale asynchronous preference write safeguard

Rapid palette/font changes can overlap async SQLite writes, and a slower
earlier write/failure must never overwrite or revert a newer selection.

- New small helper `lib/core/preferences/preference_write_queue.dart`
  (`PreferenceWriteQueue` or equivalent mixin/controller helper) used by
  `ThemePaletteController` (one queue for `light_palette`, one for
  `dark_palette`) and `AppFontController` (one queue for `app_font`):
  - **Per-key independence:** each preference key has its own version counter
    and its own serialized future chain/queue. Changing `light_palette` never
    writes, awaits, or reverts `dark_palette`, `app_font`, `theme_mode`, or
    `use_windows_accent`; a slow/failing write for one key cannot block,
    overwrite, or revert another key. The two palette selections and the font
    are not unnecessarily coupled.
  - Each user change increments that key's monotonic `version` (int), updates
    widget state immediately with a complete immutable value, and enqueues the
    write of that snapshot. Persistence calls for the key are **serialized
    through its internal future chain/queue** so write N+1 starts only after
    write N settles; the database receives writes in user-intent order and the
    final stored value for that key is the newest selection. (An
    implementation may coalesce queued writes to the latest snapshot as long
    as user-intent order, final value, and failure semantics below are
    preserved.)
  - On a persistence failure, UI state for that key is reverted to the last
    successfully persisted value **only if the failing write's version is
    still the current version** (`version == _latestVersion`). A stale failure
    from an earlier write is ignored for state (the newer selection remains)
    and must not overwrite newer persisted data; the error is surfaced only
    for the latest operation (SnackBar) or swallowed for superseded writes.
  - Startup/bootstrap values are treated as version 0; late async work never
    clobbers a newer user selection.
  - `setLightPalette`/`setDarkPalette`/`setFont` updates are full immutable
    values per key (the palette selection snapshot retains both fields, but
    each setter writes only its own key), so partial merges cannot resurrect
    stale fields.
- Tests must use a controllable delayed/failing `SettingsRepository` fake:
  1. Start write A (slow), then user selects B: state shows B; when A
     completes or fails after B was selected, it cannot revert or overwrite B;
     final state and persisted DB for that key equal B.
  2. Stale write A fails after B succeeded (or after B was selected) →
     state/DB remain B; no erroneous revert/snackbar.
  3. Latest write B fails → state reverts to the last confirmed value for that
     key and error is shown.
  4. Sequential rapid changes to `light_palette`, `dark_palette`, and `app_font`
     preserve the newest values independently; a failure or delay on one key
     does not affect the others, and no extra keys are written.
  5. Startup/bootstrap values cannot clobber a newer selection made while
     async work is pending.

### 3.6 State ownership summary

| State | Owner | Persistence key(s) | Scope |
| --- | --- | --- | --- |
| Theme mode | `ThemeModeController` (existing) | `theme_mode` | Global |
| Windows accent toggle | `AppSettings` / `appSettingsProvider` (existing) | `use_windows_accent` | Global |
| Dark/light palettes | `ThemePaletteController` (new, per-key write-ordered) | `dark_palette`, `light_palette` | Global, independent per mode |
| Font | `AppFontController` (new, write-ordered) | `app_font` | Global |
| Home/Library query, filter, sort, selection, cards, layouts | Existing providers/widgets | Unchanged | Per page |

All new keys live in the existing `setting` table; invalid values parse to
defaults without throwing. Each new preference key has its own serialized
write chain and version guard; unrelated preferences are not coupled.

## 4. File-by-File Implementation Breakdown

### New files

- `lib/core/theme/app_palette.dart` — `AppPalette` enum, ids, labels, seeds,
  parse/serialize helpers, palette list for UI.
- `lib/core/theme/app_font.dart` — `AppFont` catalog (ids, labels, verified
  family names, static file paths + weights, fallback chains, license assets),
  parse/fallback helper.
- `lib/core/preferences/preference_write_queue.dart` — per-key ordered async
  write queue + version guard helper used by appearance controllers.
- `lib/core/theme/theme_palette_controller.dart` —
  `ThemePaletteSelection` + `ThemePaletteController` + provider; per-key
  write-ordered persistence with stale-failure protection.
- `lib/core/theme/font_controller.dart` — `AppFontController` + provider using
  its own write-ordered queue.
- `lib/core/theme/font_licenses.dart` — registers bundled OFL license texts
  with `LicenseRegistry`; idempotent registration helper.
- `assets/fonts/<family>/...` — the verified static TTF files listed in
  sections 3.4 and 5 for JetBrains Mono, Inter, IBM Plex Sans, Atkinson
  Hyperlegible (400/700 only), and Noto Sans, plus each family's upstream
  SIL OFL 1.1 license text under `assets/fonts/licenses/<family>-OFL.txt`.

### Modified files

- `pubspec.yaml` — add `flutter: fonts:` family declarations and font/license
  asset entries only (implementation phase; not changed during planning).
- `lib/core/theme/app_theme.dart` — add nullable
  `fontFamily`/`fontFamilyFallback` support to `_buildTheme` (system default
  leaves both null; bundled font uses family plus `['Segoe UI', 'Arial']`);
  keep `seedColor` default and fixed `PorcelainColors`/`AmoledColors`
  overrides intact. Apply any per-palette `ColorScheme` role correction needed
  to guarantee tested contrast without changing fixed surfaces.
- `lib/core/bootstrap/app_bootstrap.dart` — load and expose
  `initialLightPalette`, `initialDarkPalette`, and `initialFont` only (no
  display/grid fields).
- `lib/data/repositories/settings_repository.dart` — add `SettingKeys` for
  `dark_palette`, `light_palette`, `app_font`; typed getters/setters with safe
  parse and default fallback.
- `lib/app.dart` — watch palette/font providers; compute light/dark seeds
  independently with the Windows-accent precedence rule; pass selected font to
  both themes; standalone startup themes use defaults.
- `lib/main.dart` — register bundled font licenses before `runApp`.
- `lib/features/more/about_page.dart` — add `about-licenses` entry opening
  Flutter's license page (`showLicensePage`), with tests that bundled font
  licenses appear.
- `lib/features/settings/settings_page.dart` — add dark/light palette pickers,
  font selector, and live font preview to the Appearance card; disable palette
  pickers while Windows accent is enabled; persist through controllers with
  per-key write-ordered error handling/snackbars.
- `lib/features/anime_detail/episode_list_controller.dart` — remove `E` prefix
  in `episodeBadgeLabel`; update doc comment.
- `lib/shared/widgets/anime_selection_bar.dart` — responsive wrapping/compact
  implementation with structured actions; remove horizontal scroll view.
- `lib/features/home/widgets/home_selection_bar.dart` — build
  `AnimeSelectionAction` list preserving all keys, labels, icons, enabled
  logic, and context-dependent remove action.
- `lib/features/library/widgets/library_selection_bar.dart` — same for
  Library actions.

### Explicitly unchanged files (must remain untouched in Phase 9)

- `lib/shared/widgets/anime_poster_card.dart` and poster/card rendering.
- `lib/features/library/widgets/library_loading_grid.dart`.
- Shared grid delegate usage, Home/Library grid layouts,
  `lib/features/home/home_page.dart` layout structure,
  `lib/features/library/library_page.dart` layout structure, and
  `lib/shared/widgets/anime_query_toolbar.dart`.
- Home/Library filter/sort/query/selection providers and
  `lib/shared/selection/anime_selection.dart`.
- `lib/features/anime_detail/widgets/episode_section.dart` (consumes
  `episodeBadgeLabel`; verify keys/labels only).
- Season poster storage/rendering and phase 7/8 functionality.

### Test files (see section 6)

New and updated tests under `test/core/theme/`,
`test/shared/widgets/` (selection bar), `test/features/home/`,
`test/features/library/`, `test/features/settings/`,
`test/features/more/` (About licenses), `test/features/anime_detail/`,
`test/features/player/`, and
`test/data/repositories/settings_repository_test.dart`.

## 5. Dependency and Asset Requirements

- **Packages:** none added. Uses Flutter Material 3 (`material_ui`), Riverpod,
  and existing repository/settings infrastructure.
- **Fonts (genuinely bundled, static TTF, offline, verified upstream):**
  - All five bundled families are SIL Open Font License 1.1; the verified
    upstream file/weight/name matrix is in section 3.4:
    - JetBrains Mono — `JetBrains Mono`; `JetBrainsMono-{Regular,Medium,SemiBold,Bold}.ttf`
      from `JetBrains/JetBrainsMono/fonts/ttf`; license `OFL.txt`.
    - Inter — `Inter`; `Inter-{Regular,Medium,SemiBold,Bold}.ttf` from the
      official Inter release archive (the repo distributes the variable
      `Inter[opsz,wght].ttf`; weights 400–700 are available as static files);
      license `LICENSE.txt`.
    - IBM Plex Sans — `IBM Plex Sans`; `IBMPlexSans-{Regular,Medium,SemiBold,Bold}.ttf`
      from `IBM/plex/packages/plex-sans/fonts/complete/ttf`; license
      `license.txt` (OFL 1.1, Reserved Font Name "Plex").
    - Atkinson Hyperlegible — `Atkinson Hyperlegible`;
      `AtkinsonHyperlegible-Regular.ttf` (400) and
      `AtkinsonHyperlegible-Bold.ttf` (700) only; upstream has no upright
      Medium/SemiBold. Do not substitute Atkinson Hyperlegible Next; license
      `OFL.txt`.
    - Noto Sans — `Noto Sans`; `NotoSans-{Regular,Medium,SemiBold,Bold}.ttf`
      from Noto's static `fonts/NotoSans/unhinted/ttf` set (Google Fonts repo
      distributes the variable `NotoSans[wdth,wght].ttf`); license `OFL.txt`.
  - Place the static TTF files under `assets/fonts/<family>/`, copy each
    upstream license verbatim (including copyright and reserved-font-name
    notices) to `assets/fonts/licenses/<family>-OFL.txt`, declare families and
    only the verified weights in `pubspec.yaml` (`flutter: fonts:`), register
    the license asset paths in the font catalog, and list the license assets
    under `flutter: assets:`. Do not bundle Segoe UI, Arial, or any
    non-redistributable font; no runtime downloads.
  - Keep the asset set lean (the 18 upright files listed above; Atkinson
    contributes 2) and verify actual filenames/family names/weights/licenses
    match the catalog and `pubspec.yaml` with an asset test.
  - License texts must be registered via `LicenseRegistry` and reachable from
    About → Open source licenses; they ship in the asset bundle and work
    offline.
- **Font fallback:** system default uses `fontFamily: null` and
  `fontFamilyFallback: null` (platform default behavior); bundled fonts use
  `fontFamilyFallback: ['Segoe UI', 'Arial']`; unknown or missing family ids
  fall back to system default. No runtime downloads.
- **Windows considerations:** bundled fonts require no native registration;
  verify font rendering, selected weights (including Atkinson 400/700), and
  license visibility in `flutter build windows` debug/release builds with the
  asset bundle offline.
- **No schema/database assets or native libraries change.**

## 6. Automated Test Plan

### Unit tests

- `test/core/theme/app_palette_test.dart` / `app_theme_test.dart` (extend):
  - Every palette id round-trips; unknown id falls back to `default`.
  - `AppTheme.light`/`dark` for every palette keep the exact fixed surface
    tokens identical to the current values: light `PorcelainColors`
    (`surface`, `surfaceContainerLowest`, `surfaceContainerLow`,
    `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`)
    and `scaffoldBackgroundColor`; dark `AmoledColors` (those six plus
    `outlineVariant`) and `scaffoldBackgroundColor`. Light `outlineVariant` is
    seed-derived and may vary; it is not part of the fixed-token assertion.
  - **Actual foreground/background contrast pairs** for all 10 palettes ×
    light/dark: compute WCAG contrast from the generated scheme's actual
    `Color` values for `primary`/`onPrimary`,
    `primaryContainer`/`onPrimaryContainer`,
    `secondary`/`onSecondary`, `secondaryContainer`/`onSecondaryContainer`,
    `tertiary`/`onTertiary`, `surface`/`onSurface`,
    `surfaceContainerLow`/`onSurface`, `surfaceContainer`/`onSurface`,
    `surfaceContainerHigh`/`onSurface`,
    `surfaceContainerHigh`/`onSurfaceVariant`,
    `surfaceContainerHighest`/`onSurfaceVariant`, `error`/`onError`,
    `errorContainer`/`onErrorContainer`; assert normal text ≥ 4.5:1 and
    large/UI/icon roles ≥ 3:1. Fail the build if any pair fails so a palette
    cannot be added with unreadable text.
  - Default palette seed still equals `AppTheme.seedColor` (`#00BCD4`).
  - Font selection sets `ThemeData.textTheme` family and fallback; system
    default leaves `fontFamily` and `fontFamilyFallback` null; bundled fonts
    set the family and fallback `['Segoe UI', 'Arial']`; unknown font falls
    back to system.
  - License registration emits entries for every bundled font family with its
    OFL 1.1 text (JetBrains Mono, Inter, IBM Plex Sans, Atkinson Hyperlegible,
    Noto Sans).
- `test/core/theme/theme_palette_controller_test.dart` /
  `settings_repository_test.dart` (extend):
  - Repository get/set for `dark_palette`, `light_palette`, `app_font`;
    malformed values fall back to defaults; persistence errors are
    `PersistenceException`; no other setting keys are touched.
  - Controller optimistic update, persistence, and revert on latest-write
    failure; light/dark palette selections update independently.
  - **Stale/overlapping async write tests** using a controllable delayed/
    failing repository fake as described in section 3.5: write A slow then
    B selected → state shows B, A completion/failure cannot revert or
    overwrite B, final state and DB equal B; stale failure ignored with no
    erroneous revert/snackbar; latest failure reverts only that key to its last
    confirmed value and reports; writes for each key are issued in user-intent
    order; rapid alternating changes to both palettes and font end on the
    latest values independently; a failure/delay on one key leaves the other
    keys unchanged; startup/bootstrap values do not clobber newer selections.
- `episode_list_controller_test.dart` (update):
  - `episodeBadgeLabel` returns `01`, `02`, `12`, `13`, `14`, `100`, `2.5`,
    `7.25`, and `null` for `null`; no `E` prefix.
  - Existing ordering/grouping tests unchanged.

### Widget tests

- Selection bar tests (`home_bulk_selection_test.dart`,
  `library_bulk_selection_test.dart`, plus a focused
  `anime_selection_bar_test.dart`):
  - At wide widths (`>= 720`, e.g., 720, 900, 1280) and compact widths
    (`< 720`, e.g., 719, 640, ~500 content widths), every action key is
    present, hit-testable, and within the screen bounds (`tester.getRect`), no
    horizontal scroll view exists at either width, and bars wrap to multiple
    rows without overflow exceptions.
  - All existing bulk operations still fire (add/remove/favourite/delete/
    select all/clear/done) on Home Default, Home Favourites, Home custom
    collection, and Library; disabled states, count text, keys, label strings,
    and action ordering are preserved. Wide mode shows the existing labels as
    visible icon+label buttons; compact mode exposes the same label strings
    via each button's tooltip and semantics.
  - Home Default/Favourites vs custom remove action distinction
    (`home-remove-from-home-button`/`Remove from Home` vs
    `home-remove-from-collection-button`/`Remove from this collection`) and
    destructive styling preserved.
  - Accessibility checks: compact icon buttons have tooltips + semantic
    labels + enabled/disabled state and adequate tap targets; keyboard/focus
    traversal order matches action order; count remains visible.
  - Existing page selection tests (long-press/checkbox selection, Escape
    focus fix in Library, selection dialogs/keys) remain green with no
    changes to page-owned selection behavior or card/checkbox keys; no shared
    selection state between Home and Library.
- `settings_page_test.dart` (extend):
  - Palette selectors update light and dark themes independently; persists and
    reloads after pumping a new app with the same database; theme mode and
    system-follow behavior unchanged.
  - **Startup preference-loading:** with saved dark/light palettes and font in
    the DB, `AppBootstrap` resolves them and the first shell frame renders
    with the saved palette/font (no default seed/font flash); standalone
    loading/error themes remain defaults while the shell waits for bootstrap.
  - Windows accent toggle overrides seeds for both themes while enabled, keeps
    stored palette keys intact, disables palette pickers with helper text, and
    restores the stored palette seeds when disabled; toggling accent never
    rewrites `light_palette`/`dark_palette`.
  - Rapid sequential palette/font changes with a controlled asynchronous
    repository end on the newest selection (UI regression test); a slow/failing
    write for one key does not change the others.
  - Font selector lists System default, JetBrains Mono, Inter, IBM Plex Sans,
    Atkinson Hyperlegible, and Noto Sans; selection applies the family to
    Material text (including card and settings text), updates the font preview
    (`setting-font-preview`) immediately, and persists across restart;
    System default restores platform behavior; malformed stored font falls
    back to system.
- `about_page_test.dart` / `more_page_test.dart` (extend):
  - `about-licenses` entry exists, opens the license page, and bundled font
    license entries (JetBrains Mono, Inter, IBM Plex Sans, Atkinson
    Hyperlegible, Noto Sans) and their OFL text are reachable/rendered offline.
  - Existing About/More keys and navigation unchanged.
- `episode_section_test.dart` (extend): row badges are `01`/`02`/`13`/`14`
  without `E`; badge keys, selection, missing, extras, and ordering unchanged.
- `player_page_test.dart` (update one expectation): subtitle shows `02`
  instead of `E02`; no other player change in Phase 9.
- Font asset test: verify each declared bundled font file and license file
  exists in the repository; verify `pubspec.yaml` declares every catalog
  family with the verified weights/files (including Atkinson 400/700 only)
  and license assets; verify catalog family names/weights match `pubspec.yaml`;
  verify license texts are OFL 1.1 with expected family entries.
- Card regression test: existing `anime_poster_card_test.dart`, Home/Library
  page layout tests, and `library_loading_grid` behavior remain unchanged and
  green.

### Regression checks

- Full `flutter test` and `flutter analyze` must pass, including Phase 7
  season-poster tests and Phase 8 Home/Library bulk-selection tests.
- Run the existing app shell/layout smoke tests.
- **Windows build verification:** `flutter build windows` completes for the
  Windows target with bundled font/license assets present; run the built app
  offline to confirm fonts render and About → licenses are reachable. No
  test results are claimed before implementation.

## 7. Manual QA Checklist

### Selection bars

- Home and Library at 1280×900, 1024×768, ~900×600, at 720px (wide
  icon+label wrapping) and below 720px (compact icon buttons with tooltips and
  accessible semantics): all actions visible/reachable with no right-edge
  clipping and no horizontal scrolling; wrapping/compact layout looks
  intentional; count stays visible; tooltips/semantics readable in compact
  mode; disabled states and action order match existing behavior.
- Home Default/Favourites vs custom collection: remove action label and
  behavior match (`Remove from Home` vs `Remove from this collection`);
  Add to collections, favourite/unfavourite, select all/clear, delete, done all
  work.
- Library: select all, clear, favourite/unfavourite, delete, done work;
  Escape still exits selection mode (Phase 8 regression); card selection and
  all existing keys behave exactly as before; page-owned selection state is
  unchanged.

### Episode badges

- Detail page rows show `01`, `02`, `13`, `14`, `100`, fractional values
  without `E`; ordering, season/group chips, filters, and watched behavior
  unchanged.
- Player subtitle shows the same number without `E`.

### Themes and palettes

- AMOLED dark background stays true black across all 10 dark palettes; light
  background stays porcelain/cream (not pure white) across all light palettes.
- Set different dark and light palettes, switch Theme mode System/Light/Dark:
  each mode uses its own palette; system follows Windows light/dark.
- Visually inspect text, buttons, chips, inputs, dialogs, selection outlines,
  and destructive actions in every palette (including White and Yellow) for
  readable foreground/background contrast; no overly bright dark components.
- Change palettes/fonts rapidly in succession; the final selection is what
  displays and what persists, and changing one preference does not alter
  unrelated settings.
- Enable Windows accent: both themes follow Windows accent; stored dark/light
  palette selections are unchanged; disable: stored palettes return. Restart
  app: palettes and theme mode persist.
- Restart with saved palettes and font: the shell appears with the saved
  appearance and no visible default theme/font flash.

### Fonts

- Select System default, JetBrains Mono, Inter, IBM Plex Sans, Atkinson
  Hyperlegible, Noto Sans; text changes across Home, Library, cards, detail,
  Settings, More, dialogs, and player overlay; no missing glyph boxes in
  titles or UI labels. The Appearance preview line updates immediately and
  matches the chosen font; System default restores the normal platform font
  (and its fallback behavior).
- Atkinson Hyperlegible renders its available 400/700 weights; other bundled
  families render Regular/Medium/SemiBold/Bold as declared.
- Disconnect network/offline: all bundled fonts, including JetBrains Mono,
  still work.
- Restart: font persists; manually corrupting the stored font value falls back
  to system default without a crash.
- About → Open source licenses opens the license interface and shows bundled
  font licenses (JetBrains Mono, Inter, IBM Plex Sans, Atkinson Hyperlegible,
  Noto Sans) with their OFL 1.1 text while offline.

### Layout regression

- Home and Library grids, `AnimePosterCard` appearance/interactions,
  loading skeletons, search/sort/filter toolbars, and page layouts are
  unchanged from Phase 8 behavior.

## 8. Risks and Mitigations

1. **Selection bar API change breaks tests/keys or selection behavior** —
   Preserve every existing key, label string, callback, disabled rule, action
   order, and page-owned selection state; render keyed controls at all widths;
   keep existing labels as visible icon+label buttons at `>= 720` and as
   tooltips/semantics on compact icon buttons at `< 720`; add wide/compact +
   accessibility tests for both pages and run existing selection/Escape tests
   unchanged. Do not touch `AnimePosterCard` or introduce shared selection
   state.
2. **Palette contrast failures (White/Yellow may generate weak pairs)** —
   Verify actual generated foreground/background pairs programmatically for
   all 10 palettes × both modes; adjust seeds or scheme role overrides in
   `AppTheme` if any pair fails; keep fixed Porcelain surfaces (six light
   tokens) and AMOLED surfaces + `outlineVariant` identical and test them.
3. **Overlapping preference writes/failures** — Use a per-key serialized write
   queue with a version guard; capture immutable values; test delayed/failing
   writes and confirm latest intent wins, stale failures cannot revert newer
   selections, and unrelated keys are not coupled or overwritten.
4. **Default vs Cyan ambiguity / Windows accent precedence** — Default keeps
   the current cyan seed; Cyan uses a distinct deeper seed; Windows accent
   overrides while enabled and disabled pickers explain this; stored palette
   keys survive untouched and resume when disabled.
5. **Font licensing/offline availability/weights/visibility** — Bundle only
   the verified static TTF files for SIL OFL 1.1 families (Atkinson 400/700
   only; no substituted Next family), copy upstream license texts verbatim,
   register license assets in `LicenseRegistry`, expose them via About → Open
   source licenses, add asset-presence/family/weight/license tests, and verify
   an offline `flutter build windows` build.
6. **Persisted invalid values** — Strict parsing with safe defaults; no schema
   change; add repository tests for malformed strings.
7. **Phase 7/8 worktree regression** — Do not alter season poster storage/
   rendering, `AnimePosterCard`, page layouts, or selection semantics; run the
   full existing test suite and manual Escape-focus check.
8. **Starting Phase 10 before Phase 9 is verified** — Keep the implementation
   sequence gate: Phase 9 tests/analyze/Windows build/manual QA complete
   first.
9. **Startup theme/font flash or preference coupling** — Resolve initial
   palettes/font in `AppBootstrap` before the shell renders, seed controllers
   from bootstrap, leave standalone loading/error themes on defaults, keep
   per-key write queues independent, and add startup preference-loading tests.

## 9. Implementation Order

1. **Foundations and persistence:** `AppPalette`, `AppFont` catalog with the
   verified file/weight/license matrix, `SettingsRepository` keys/getters/
   setters, `AppBootstrap` initial palette and font values, per-key
   `PreferenceWriteQueue`, palette/font controllers and providers (including
   stale-write, independence, and startup-loading tests).
2. **Theme and font application:** `AppTheme` nullable font parameters
   (`null` for system default) and any contrast-driven role corrections,
   `app.dart` independent seed composition and font wiring, Settings
   Appearance UI (palettes + font + preview), verified bundled font and license
   assets, `pubspec.yaml` declarations, `font_licenses.dart` registration in
   `main.dart`, About license entry.
3. **Episode badge presentation:** `episodeBadgeLabel` change and test updates
   (including player subtitle expectation), verifying all helper uses.
4. **Responsive selection bars:** structured `AnimeSelectionAction`,
   `AnimeSelectionBar` rewrite, Home/Library bar wiring preserving keys/labels/
   order/disabled state, wide (>= 720) vs compact (< 720) tests and
   accessibility checks.
5. **Verification and QA gate:** full `flutter test`, `flutter analyze`,
   Windows debug/release build verification with bundled fonts/licenses
   offline, contrast/offline/license/preview manual QA, Phase 7/8 regression
   QA. Only after Phase 9 is complete and verified should Phase 10 start.

## 10. Acceptance Criteria

- Home and Library selection bars: at `>= 720px` show the selection count and
  wrapping icon-plus-label actions; at `< 720px` show the count and compact
  icon buttons with tooltips and accessible semantics; no horizontal scrolling
  or clipping at any width; all existing action keys, label strings,
  callbacks, disabled states, and ordering are preserved; Home's
  Default/Favourites vs custom-collection distinction and page-owned selection
  state are preserved; narrow-window and accessibility tests pass.
- Episode badges display whole numbers `01`, `02`, `100` and fractional values
  like `2.5` with no `E` prefix, null stays null; every helper use (episode
  details rows and player subtitle) is verified/updated; numbering, grouping,
  ordering, detection, and DB data are unchanged.
- Ten accent palettes with the exact seeds are independently selectable for
  dark and light; fixed AMOLED-black and Porcelain surfaces are preserved;
  Windows accent overrides both themes while enabled and stored palette keys
  remain intact and reactivate when disabled; automated actual
  foreground/background contrast tests pass in both modes; preferences persist
  safely with per-key serialized writes/version guards and survive restarts.
- Font setting includes System default plus genuinely bundled offline static
  JetBrains Mono, Inter, IBM Plex Sans, Atkinson Hyperlegible, and Noto Sans;
  System default restores platform default behavior; bundled fonts use the
  `Segoe UI`/`Arial` fallback; Appearance has selection and live preview;
  values persist safely; OFL 1.1 license texts are bundled, registered via
  `LicenseRegistry`, and accessible offline from the About/license interface.
- Startup preferences (theme mode, palettes, font, Windows accent, etc.) are
  loaded before the shell appears with no visible theme/font flash; rapid
  consecutive changes preserve the latest user intent and an older write or
  failure cannot overwrite/revert it; unrelated preferences are not coupled.
- No display-mode or grid-size customization, preference state, widgets, page
  integration, tests, risks, or QA steps are added; existing Home/Library
  layouts, loading grids, grid delegates, and `AnimePosterCard` rendering
  remain unchanged.
- All existing Phase 7/8 tests and new tests pass; `flutter analyze` is clean;
  Windows build verification and manual QA are complete; no Drift schema
  migration or new dependencies were introduced; existing Phase 7/8 behavior
  is preserved. Phase 10 does not start until these are verified.
