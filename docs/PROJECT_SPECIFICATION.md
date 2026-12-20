# Anime Library — Desktop App Plan

> A personal Windows desktop app that catalogs anime folders scattered across drives into one beautiful, searchable library. No playback. Just: find it, see it, open its folder.

This document is written so an AI coding agent can build the app phase by phase. Read sections 1–6 fully before writing any code, then follow section 7 in order.

---

## 1. Project summary

**Problem.** Anime folders live on many drives (D:, E:, external disks). Finding one means searching every drive. Folders have no thumbnails, genres or status.

**Solution.** A local-first desktop app that stores a *record* for each anime (name, poster, folder path, categories, status, notes) in SQLite, and shows them as a poster library. One click opens the real folder in Windows Explorer. The app never moves, renames or deletes the user's files.

**Confirmed requirements**

| Topic | Decision |
|---|---|
| Platform | Windows only |
| Look | Material You (Material 3). Default dark = true AMOLED black. Light = "porcelain" (warm off-white). Structure inspired by Mangayomi |
| Data | One SQLite file. Thumbnails copied into a folder inside the app folder; only their relative path is stored in SQLite |
| Adding anime | One by one through a form. No bulk import |
| Online autofill | Optional "Autofill" button in the form (AniList). Manual entry always works |
| Collection size | About 100–500 anime |
| Extra tracking | Watch status: Watching / Completed / Dropped (plus "none") |
| Library page | Poster grid + search + filters + sort |
| Missing folders | Show a clear warning and let the user **re-link the path manually** |
| Backup | Built-in export/import of DB + thumbnails as one `.zip` |
| Playback | None, ever |
| Operations | Full CRUD for anime, categories and home tabs |

---

## 2. Feasibility

**Very feasible.** Nothing here is technically hard. It is a classic CRUD app with a file picker, a recursive file counter and one optional web API. At 100–500 items, performance is not a concern. A single developer (or one agent) can reach a solid v1 in roughly 6 focused phases.

Risk areas (all manageable, covered later): Windows file permissions, drive letters changing on external disks, slow folder scans on HDDs, and writing files next to the `.exe` when installed in a protected folder.

---

## 3. Recommended stack

### Decision: **Flutter (Windows desktop) + Dart + SQLite via Drift**

**Why Flutter**

1. **Material You is native.** Flutter ships Material 3 widgets. Mangayomi itself is a Flutter app, so matching its look is the natural path rather than imitating it with CSS.
2. **Real desktop app.** Compiles to a native Windows `.exe`, small and fast, no bundled browser engine.
3. **Great for agents.** One language, one UI toolkit, mature packages for everything below, strong hot reload for fast iteration.
4. **Windows accent color support.** The `dynamic_color` package can read the user's Windows accent color for a true Material You feel.

**Alternatives considered**

| Option | Verdict |
|---|---|
| Tauri + React + Material UI | Good, smaller binary, but needs Rust + JS + a web Material imitation. More moving parts for a beginner |
| Electron + React | Works, but heavy (100+ MB), and Material 3 is imitation |
| .NET WinUI 3 / WPF | Fluent design, not Material You. Material look is a fight |
| Python + PySide/Tkinter | Hard to get a polished Material 3 poster-grid UI |

### Package list

| Purpose | Package |
|---|---|
| State management | `flutter_riverpod` |
| Navigation | `go_router` |
| SQLite ORM + migrations | `drift` + `sqlite3_flutter_libs` (+ `drift_dev`, `build_runner`) |
| Material You colors | `dynamic_color` (optional, with a fixed fallback seed) |
| Folder / file pickers | `file_picker` |
| Open Explorer, URLs | `url_launcher` and `dart:io` `Process` |
| Zip backup | `archive` |
| HTTP (AniList) | `dio` or `http` |
| Image cache | `cached_network_image` is not needed (thumbnails are local); use `Image.file` with `cacheWidth` |
| Window sizing and title bar | `window_manager` |
| Paths | `path`, `path_provider` |
| Settings (theme mode, sort) | store in the SQLite `settings` table (keeps backup to one file) |

### Environment setup (Windows)

1. Install Flutter SDK, run `flutter doctor`.
2. Install **Visual Studio 2022** with the workload **"Desktop development with C++"** (required for Windows builds).
3. Enable desktop: `flutter config --enable-windows-desktop`.
4. Create project: `flutter create --platforms=windows anime_library`.

---

## 4. App folder and data layout (backup friendly)

The user wants everything inside the app folder so backup is easy. Use **portable mode**:

```
AnimeLibrary/                  <- the folder containing anime_library.exe
├─ anime_library.exe
├─ (flutter dlls and data)
└─ userdata/
   ├─ library.sqlite
   └─ thumbnails/
      ├─ 0001_a1b2c3.jpg
      └─ ...
```

**Rules**

- Resolve the data folder as `<exe directory>/userdata/`.
- **Fallback:** if that folder is not writable (for example installed under `Program Files`), use `%APPDATA%/AnimeLibrary/userdata/` and show a one-time note in Settings explaining where data lives. Distribute the app as a **portable zip** to avoid this.
- Store thumbnail paths in SQLite **relative to `userdata/`** (e.g. `thumbnails/0001_a1b2c3.jpg`). This keeps the DB valid if the whole folder is moved.
- Name thumbnail files `<animeId>_<random6>.<ext>` so replacing a poster never collides with the image cache.
- Anime folder paths (`folder_path`) are stored as **absolute** paths, because they point outside the app.

---

## 5. Database design (SQLite)

Use Drift with schema versioning from day one (`schemaVersion = 1`, migrations ready).

```sql
-- Core record
CREATE TABLE anime (
  id              INTEGER PRIMARY KEY AUTOINCREMENT,
  title           TEXT    NOT NULL,
  folder_path     TEXT    NOT NULL,          -- absolute Windows path
  thumbnail_path  TEXT,                      -- relative to userdata/, nullable
  description     TEXT,
  episode_current INTEGER,                   -- "episode number" the user is on (nullable)
  episode_total   INTEGER,                   -- official total episodes (nullable)
  watch_status    TEXT NOT NULL DEFAULT 'none'
                  CHECK (watch_status IN ('none','watching','completed','dropped')),
  is_favorite     INTEGER NOT NULL DEFAULT 0,
  video_count     INTEGER,                   -- cached result of last scan (nullable = never scanned)
  last_scanned_at TEXT,                      -- ISO 8601
  created_at      TEXT NOT NULL,
  updated_at      TEXT NOT NULL
);
CREATE INDEX idx_anime_title    ON anime(title COLLATE NOCASE);
CREATE INDEX idx_anime_favorite ON anime(is_favorite);

-- User-defined categories (genres) managed in Settings
CREATE TABLE category (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL UNIQUE COLLATE NOCASE,
  sort_order INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE anime_category (
  anime_id    INTEGER NOT NULL REFERENCES anime(id)    ON DELETE CASCADE,
  category_id INTEGER NOT NULL REFERENCES category(id) ON DELETE CASCADE,
  PRIMARY KEY (anime_id, category_id)
);

-- Custom Home tabs (e.g. "Watch after exam", "Must watch")
CREATE TABLE home_tab (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL UNIQUE COLLATE NOCASE,
  sort_order INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE anime_home_tab (
  anime_id    INTEGER NOT NULL REFERENCES anime(id)    ON DELETE CASCADE,
  home_tab_id INTEGER NOT NULL REFERENCES home_tab(id) ON DELETE CASCADE,
  PRIMARY KEY (anime_id, home_tab_id)
);

-- Key/value app settings
CREATE TABLE setting (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
-- keys: theme_mode (system|light|dark), library_sort, library_sort_desc,
--       grid_density, use_system_accent (0|1)
```

Notes:

- Enable `PRAGMA foreign_keys = ON` on every connection.
- Deleting an anime deletes its links automatically, **and the app must also delete its thumbnail file**.
- Deleting a category or home tab only removes the links, never the anime.
- An anime can belong to **many** home tabs.
- Home page "Favourites" is the always-first, fixed tab (not stored in `home_tab`). Custom tabs come after it.

---

## 6. Features in detail

### 6.1 Navigation (Mangayomi style)

Desktop layout using a **`NavigationRail`** on the left (collapsible labels):

1. **Home** (favourites + custom tabs)
2. **Anime** (full library)
3. **Settings**

A floating **"Add anime"** button (extended FAB) sits on the Anime page. Anime detail opens as a full page (back arrow), not a dialog.

### 6.2 Anime page (library)

- Responsive poster grid (`SliverGridDelegateWithMaxCrossAxisExtent`, about 170 px wide cards, 2:3 poster ratio).
- Each card: poster, title (max 2 lines), small badges:
  - ★ if favourite
  - red **"No episodes"** chip when `video_count == 0`
  - orange **"Folder missing"** chip when the path does not exist
  - small status dot (watching / completed / dropped)
- Missing poster → tasteful placeholder with the first letter of the title on a tonal container color.
- **Search bar** (top, instant, matches title; case-insensitive).
- **Filters** (bottom sheet or side panel): categories (multi-select, match **any** or **all** toggle), watch status, favourites only, "No episodes only", "Folder missing only".
- **Sort**: title A→Z / Z→A, recently added, recently edited, episode count. Persist the choice in `setting`.
- Show result count ("42 of 318").

### 6.3 Add / Edit form

Fields:

| Field | Type | Required |
|---|---|---|
| Title | text | yes |
| Folder path | text + "Browse" button (folder picker) | yes, must exist at save time |
| Thumbnail | image picker (jpg/png/webp), preview | no |
| Categories | multi-select chips/dropdown from Settings categories | no |
| Watch status | segmented button | no (default none) |
| Current episode | number | no |
| Total episodes | number | no |
| Description | multiline text | no |

Behavior:

- Same screen used for create and edit.
- If there are **no categories yet**, the category field shows a hint: "No categories yet. Add some in Settings" with a button that navigates there.
- **Autofill button** (see 6.6) fills title-matched poster, description and total episodes. The user can edit everything afterward.
- On save: copy the chosen image into `userdata/thumbnails/`, store the relative path, run a first video scan, store `video_count`.
- On edit with a changed image: write the new file, then delete the old one.
- Warn (do not block) on a duplicate folder path already used by another anime.
- Validate: title not blank, path is an existing directory, numbers are non-negative.

### 6.4 Anime detail page

Shows: large poster, title, favourite toggle, watch status, categories as chips, description, episode progress, folder path (selectable text), and:

- **Video file count**: counts video files **recursively** through all subfolders. Folders are never counted.
  - `N episodes` normally.
  - If the count is 0, show **"No episodes"** prominently in **red** (error color), even when many empty subfolders exist.
- **Open in Explorer** button (one click).
- **Re-scan** icon button (refreshes the count).
- **Add to Home tab** control: pick one or more custom tabs.
- Edit and Delete actions in the app bar. Delete needs a confirm dialog and says clearly: "Only removes it from the library. Your files are not deleted."

**Video extensions to count** (case-insensitive):
`.mkv .mp4 .avi .mov .wmv .flv .webm .m4v .ts .mpg .mpeg .ogm .m2ts`
Keep this list in one constant and expose it in Settings later if wanted.

**Scan implementation**

- Run in a background `Isolate` (`Isolate.run` / `compute`) so the UI never freezes, especially on slow HDDs.
- `Directory(path).list(recursive: true, followLinks: false)`, wrapped in try/catch per entry so one unreadable subfolder does not abort the scan (catch `FileSystemException`).
- Count only `File` entries whose extension is in the video set.
- Return a result type: `FolderMissing | Ok(count)`, so the UI can tell "folder missing" from "0 videos".
- Scan on: save, open detail page, manual re-scan. Cache result in `video_count` and `last_scanned_at` so the grid can show the red chip instantly without scanning 500 folders at startup.
- Optional setting: "Verify all folders at startup" running a throttled background check (max 2 concurrent) that only checks `Directory.exists` (cheap), not the full recursive count.

### 6.5 Missing folder handling (re-link)

When the folder does not exist (moved, drive disconnected, renamed):

- Grid card shows the orange **"Folder missing"** chip.
- Detail page shows a warning banner: "This folder can't be found. The drive may be disconnected or the folder moved." with a **"Re-link folder"** button.
- Re-link opens the folder picker, validates the directory, updates `folder_path`, and rescans.
- Do **not** mark it "No episodes" in this state. These are two distinct states with different colors and wording.
- "Open in Explorer" is disabled while the folder is missing.

### 6.6 AniList autofill (optional)

- Endpoint: `https://graphql.anilist.co` (POST, no API key). Rate limit is about 90 requests/minute, so never auto-fire per keystroke. Fire only on button press.
- Flow: user types a title → presses **Autofill** → app searches AniList by title → shows a **results dialog** (poster, title, year) → user picks the correct one → form fields fill in.
- Fields to read: `title { romaji english }`, `description(asHtml: false)`, `episodes`, `coverImage { extraLarge }`, `genres`.
- Description may contain HTML like `<br>`; strip or convert it to plain text.
- Download the cover to a temp file first, then treat it like a picked image (copy into `thumbnails/` only on Save).
- Optional: offer a "Match AniList genres to my categories" checkbox that auto-selects categories with the same name (never auto-creates new ones).
- Must fail gracefully when offline: show a snackbar "Couldn't reach AniList", the form stays usable.
- Add a 10 second timeout.

### 6.7 Home page

- Top: a `TabBar` with **Favourites** first, then the user's custom tabs.
- Favourites tab = all anime with `is_favorite = 1`.
- Custom tab = anime linked via `anime_home_tab`.
- Same card widget and grid as the Anime page. Long-press or right-click on a card: "Remove from this tab".
- A "+" button at the end of the tab bar creates a new tab (name dialog). Tab menu: rename, delete (confirm; anime are kept), reorder (drag, optional for v1).
- Empty states with friendly copy: "No favourites yet. Open an anime and tap the star."

### 6.8 Settings page

1. **Appearance**: Theme mode (System / Light / Dark), "Use Windows accent color" switch.
2. **Categories**: list, add, rename, delete (confirm: "Removed from N anime"), drag to reorder.
3. **Library**: toggle "Check folders at startup".
4. **Backup & restore**:
   - **Export**: creates `AnimeLibrary-backup-YYYY-MM-DD.zip` containing `library.sqlite` and the whole `thumbnails/` folder. User picks the save location.
   - **Import**: user picks a zip, app validates it contains `library.sqlite`, shows a confirm dialog ("This replaces your current library"), then safely swaps data (see below).
5. **About**: version, data folder location with an "Open data folder" button.

**Safe backup/restore**

- Before exporting, run `PRAGMA wal_checkpoint(TRUNCATE)` (or close the DB) so the `.sqlite` file is complete.
- Before importing, automatically copy the current `userdata/` to `userdata_backup_before_restore/` so a bad restore can be undone manually.
- Extract to a temp folder first, validate, then swap folders, then restart the DB connection and refresh all providers.
- Guard against zip-slip: reject any zip entry whose resolved path leaves the target folder.

---

## 7. Design system

### Theme setup

- `useMaterial3: true`.
- Seed color: default to a pleasant fixed seed (for example a soft indigo/violet `#6750A4`) so the app looks good even without Windows accent support. If "Use Windows accent color" is on, use `dynamic_color`.
- Build color schemes with `ColorScheme.fromSeed(seedColor: ..., brightness: ...)`.

### Dark: AMOLED black

Override the generated scheme so surfaces are true black:

| Token | Value |
|---|---|
| `surface` / `scaffoldBackground` | `#000000` |
| `surfaceContainerLowest` | `#000000` |
| `surfaceContainerLow` | `#0A0A0A` |
| `surfaceContainer` | `#101010` |
| `surfaceContainerHigh` | `#161616` |
| `surfaceContainerHighest` | `#1D1D1D` |
| Outline variant | low-contrast gray, around `#2A2A2A` |

Keep the primary/secondary/tertiary from the seed so accents still feel Material You. Cards use thin outlines or tonal containers instead of shadows (shadows are invisible on black).

### Light: Porcelain

Warm, slightly creamy off-white, never pure white:

| Token | Value |
|---|---|
| `surface` / `scaffoldBackground` | `#F7F5F0` |
| `surfaceContainerLowest` | `#FFFFFF` |
| `surfaceContainerLow` | `#F2EFE9` |
| `surfaceContainer` | `#ECE8E1` |
| `surfaceContainerHigh` | `#E6E1D9` |
| `surfaceContainerHighest` | `#E0DAD1` |

### Visual details

- Corner radius: 16 px for cards, 28 px for dialogs and sheets (M3 defaults).
- Poster cards: 2:3 aspect ratio, rounded 14 px, subtle gradient at the bottom behind the title for legibility, hover effect (slight scale 1.03, 120 ms) because this is a mouse-driven desktop app.
- Use `FilledButton`, `FilledButton.tonal`, `SegmentedButton`, `FilterChip`, `SearchBar`, `NavigationRail`, `Badge`.
- Red "No episodes" uses `colorScheme.error` / `errorContainer`. Orange "Folder missing" uses a custom warning color defined once in a `ThemeExtension`.
- Smooth page transitions (fade-through), but keep animations short.
- Minimum window size around 900 × 600. Remember window size and position (optional).

---

## 8. Suggested project structure

```
lib/
├─ main.dart
├─ app.dart                    # MaterialApp.router, theme wiring
├─ core/
│  ├─ theme/                   # app_theme.dart, amoled.dart, porcelain.dart, extensions
│  ├─ paths/                   # userdata folder resolution, thumbnail helpers
│  ├─ constants.dart           # video extensions, defaults
│  └─ utils/                   # html_to_text, debounce
├─ data/
│  ├─ db/                      # drift tables, database.dart, migrations
│  ├─ repositories/            # anime_repo, category_repo, home_tab_repo, settings_repo
│  ├─ services/
│  │  ├─ folder_scanner.dart   # isolate-based video counter
│  │  ├─ explorer_service.dart # open in explorer
│  │  ├─ anilist_service.dart
│  │  └─ backup_service.dart
├─ features/
│  ├─ home/
│  ├─ library/                 # grid, search, filter, sort
│  ├─ anime_detail/
│  ├─ anime_form/
│  └─ settings/
└─ shared/
   └─ widgets/                 # anime_card, empty_state, status_chip, confirm_dialog
```

Keep UI, state (Riverpod providers) and data (repositories) separate. UI never talks to Drift directly.

---

## 9. Important implementation details

**Open folder in Explorer**

```dart
// Use Process.run, not url_launcher, for reliability with paths containing spaces.
await Process.run('explorer.exe', [folderPath]);
```

Note: `explorer.exe` often returns exit code `1` even on success, so **do not treat a non-zero exit code as an error**. Check `Directory(folderPath).exists()` first instead.

**Paths**

- Normalize with the `path` package. Windows paths use backslashes; handle both on input.
- Do not assume a drive is present at startup. Never crash on a missing drive.
- Network or very long paths (over 260 chars) can fail. Catch exceptions and show a friendly message.

**Thumbnails**

- Decode with `Image.file(file, cacheWidth: 400)` so 500 posters stay light on memory.
- On import from AniList or a picked file, optionally downscale to max 600 px wide and save as JPEG quality 85 using the `image` package (in an isolate). This keeps backups small.
- Delete orphan thumbnails (files with no DB row) via a hidden "Clean up" action in Settings > Library (optional).

**Transactions**

- Saving an anime (row + category links + thumbnail copy) should be one transaction. If the image copy fails, roll back and show an error.

**Database connection**

- One shared Drift database instance exposed via Riverpod. Use `NativeDatabase.createInBackground` so queries do not block the UI.

---

## 10. Build phases (follow in order)

Each phase ends with a working, runnable app and a short manual test.

### Phase 0: Setup (half a day)
- [ ] Install Flutter + Visual Studio C++ workload, `flutter doctor` is clean.
- [ ] Create the project, add packages, set minimum window size with `window_manager`.
- [ ] Commit to git.
**Done when:** an empty window opens via `flutter run -d windows`.

### Phase 1: Theme and shell
- [ ] Implement AMOLED dark and Porcelain light themes, theme mode switch (System/Light/Dark).
- [ ] `NavigationRail` with Home / Anime / Settings and `go_router`.
- [ ] Placeholder pages and reusable empty-state widget.
**Done when:** switching theme visibly changes everything; dark background is pure `#000000`.

### Phase 2: Database and paths
- [ ] Resolve `userdata/` (portable, with AppData fallback), create folders on first run.
- [ ] Drift schema from section 5, migrations scaffold, foreign keys on.
- [ ] Repositories with unit tests (insert, update, delete cascade, queries).
**Done when:** tests pass and `library.sqlite` appears in `userdata/`.

### Phase 3: Categories (Settings)
- [ ] Settings page: add, rename, delete, reorder categories.
**Done when:** categories persist after restarting the app.

### Phase 4: Add / Edit / Delete anime (CRUD core)
- [ ] Form with all fields, folder picker, image picker with preview, validation.
- [ ] Thumbnail copy into `thumbnails/`, relative path stored.
- [ ] Edit (including image replacement) and Delete (with file cleanup and confirm dialog).
- [ ] Folder scanner service (isolate) used on save.
**Done when:** the user can add, edit and delete an anime and see the files in `userdata/thumbnails/` change accordingly.

### Phase 5: Library page
- [ ] Poster grid with `AnimeCard` and badges (no episodes, folder missing, favourite, status).
- [ ] Search, filters, sort, result count, persistence of sort.
- [ ] Hover effects, placeholder poster.
**Done when:** with 300 dummy entries (add a debug "seed data" button) scrolling is smooth and search is instant.

### Phase 6: Detail page
- [ ] Detail layout, favourite toggle, watch status, categories chips, progress.
- [ ] Recursive video count with red "No episodes" state, re-scan button.
- [ ] **Open in Explorer** button.
- [ ] Missing-folder banner with **Re-link folder** flow.
**Done when:** a folder with only empty subfolders shows red "No episodes", and a renamed folder shows the missing banner and can be re-linked.

### Phase 7: Home page
- [ ] Favourites tab + custom tabs (create, rename, delete).
- [ ] Add/remove anime to tabs from the detail page and from card context menu.
**Done when:** favouriting an anime makes it appear on Home immediately.

### Phase 8: AniList autofill
- [ ] Service, results dialog, fill form, download cover to temp, HTML cleanup.
- [ ] Offline and timeout handling.
**Done when:** autofill works for 5 well-known titles and degrades gracefully with Wi-Fi off.

### Phase 9: Backup and restore
- [ ] Export zip, import zip with validation, auto safety copy, provider refresh.
**Done when:** exporting, deleting `userdata/`, and importing restores the exact same library with posters.

### Phase 10: Polish and release
- [ ] Empty states, loading skeletons, error snackbars, keyboard shortcuts (Ctrl+N new anime, Ctrl+F focus search, Esc back).
- [ ] App icon, window title, About page.
- [ ] `flutter build windows --release`, zip the `build/windows/x64/runner/Release/` folder as the portable app.
- [ ] Optional later: installer with Inno Setup or MSIX.

---

## 11. Edge cases checklist

- Title or path with unusual characters (Japanese, emoji, `[ ] ( )`, very long names).
- Same folder added twice (warn).
- Folder is on a disconnected external drive (missing state, not "no episodes").
- Folder contains only `.zip`/`.rar` files (counts as 0 videos by design; mention it in a tooltip).
- Unreadable subfolders or permission denied (skip, do not crash).
- Very large folders on HDD (scan is async, show a small progress indicator).
- Thumbnail file deleted manually from disk (show placeholder, do not crash).
- Deleting an anime while its scan is running (ignore the late result).
- Restoring a backup made on another PC where drive letters differ (anime show "Folder missing"; user re-links).
- App launched from a read-only location (AppData fallback).
- Duplicate category or tab names (case-insensitive unique, friendly error).

---

## 12. Testing

- **Unit tests:** repositories, scanner (create a temp directory tree with nested videos, empty subfolders, mixed extensions), AniList response parsing (use a saved JSON sample), backup zip-slip rejection.
- **Widget tests:** form validation, card badges for each state.
- **Manual script (before release):**
  1. Add 3 anime from 2 different drives.
  2. Rename one folder, confirm missing state, re-link.
  3. Make a folder with only empty subfolders, confirm red "No episodes".
  4. Export, wipe, import, compare.
  5. Switch themes, confirm AMOLED black and porcelain.

---

## 13. Out of scope (do not build)

- Video playback or streaming.
- Moving, renaming or deleting the user's anime files.
- Bulk folder import.
- Cloud sync or accounts.
- Torrent or download features.
- Non-Windows platforms.

**Possible future ideas:** drag a folder onto the window to prefill the add form, grouping by season, a statistics page, custom accent color picker, export a plain `.csv` list.

---

## 14. Instructions for the building agent

1. Build strictly phase by phase (section 10). After each phase, run the app and confirm the "Done when" line before moving on.
2. Never touch the user's anime folders except to **read** (list files) or open them in Explorer.
3. Keep all user data under `userdata/`. No other persistent storage (no `shared_preferences`).
4. Keep every long operation off the UI thread.
5. Prefer small, readable files and clear names over clever abstractions. The owner is a beginner and will read this code.
6. After each phase, write a short note of what was done and how to run it.
7. If a requirement is ambiguous, choose the simplest option that matches this document and list the assumption in the notes.
