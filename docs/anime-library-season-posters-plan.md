# Anime Library — Season Posters (Change Plan v3)

> **One small feature, five small steps.** Each season of an anime can have its own poster. Picking a season chip on the detail page swaps the poster.
> Everything else in the app stays exactly as it is. Do not touch anything that is not listed here.

---

## 1. At a glance

| | |
|---|---|
| **What** | Optional poster per season, chosen in the Add/Edit form, shown on the detail page when that season is selected |
| **Database** | One new column: `episode_group.thumbnail_path` (schema version 3 → **4**) |
| **Form** | A new "Season posters" section, shown **only** when the folder has 2 or more season groups |
| **Detail page** | The poster follows the selected season chip, with fallback to the main poster |
| **Unchanged** | Main poster field, library grid, Home page, cards, AniList autofill, backup logic, player |
| **Effort** | About 1 day |

---

## 2. The rules (read this first)

These five rules decide everything. If something is unclear, go back to this table.

| # | Rule |
|---|---|
| 1 | The **main poster** field works exactly as it does today. It is still the poster used by the library grid, Home page and cards |
| 2 | **Season posters are optional.** A season without one uses the main poster |
| 3 | A folder counts as **multi-season** when the scanner finds **2 or more groups**. This is the same rule that already decides whether season chips appear |
| 4 | Posters can be set for **subfolder groups only**. The **Main** group (videos directly in the anime folder) always uses the main poster, so it never gets its own picker |
| 5 | If the folder is **not** multi-season (0 or 1 group), the form looks exactly like today: one poster picker only |

### Example

```
D:\Anime\Attack on Titan\
├─ AOTs1\   → picker shown
├─ AOTs2\   → picker shown
├─ AOTs3\   → picker shown
├─ AOTs4\   → picker shown
└─ OVA.mkv  → group "Main": no picker, uses the main poster
```

Result: **1 main poster + up to 4 optional season posters.**

---

## 3. Step 1 — Database (P0)

> **Schema reconciliation:** Phase 6 already introduced schema v3 (`home_tab.is_default`), so this feature introduces **v4**, not v3. The migration adds only `episode_group.thumbnail_path`.

Bump Drift `schemaVersion` from **3 to 4** and add the column:

```sql
ALTER TABLE episode_group ADD COLUMN thumbnail_path TEXT;  -- relative to userdata/, nullable
```

In Drift: `if (from < 4) await m.addColumn(episodeGroup, episodeGroup.thumbnailPath);`

Guard note: the existing `if (from < 2)` branch creates `episode_group` with the current schema (already including `thumbnail_path`), so only add the column when the table pre-existed:

```dart
if (from < 4 && from >= 2) {
  await m.addColumn(episodeGroup, episodeGroup.thumbnailPath);
}
```

This keeps v1 → v4, v2 → v4 and v3 → v4 all valid.

Notes:

- The path is stored **relative to `userdata/`**, like `anime.thumbnail_path`, e.g. `thumbnails/12_s_a1b2c3.jpg`.
- The identity of a season is `(anime_id, group_key)`. `group_key` is the first-level folder name, as before.
- `episode_group` rows may not exist yet for a season. **Create the row on demand** (upsert) the moment a poster is saved. Do not change the episode scanner.
- Add a migration test: open a v3 database (with anime, episodes, episode groups, collections and progress), upgrade, confirm old data is intact and every existing `episode_group.thumbnail_path` is `NULL`.

---

## 4. Step 2 — Season detection helper (P0)

Add **one** function that the form can call before the anime exists in the database:

```dart
// Returns the groups found under a folder, using the SAME grouping rule as the episode scanner.
Future<List<DetectedGroup>> detectGroups(String folderPath);

class DetectedGroup {
  final String groupKey;     // '' for Main, otherwise the first-level subfolder name
  final int videoCount;
}
```

- **Reuse the existing scanner's grouping code.** Do not write a second implementation of the rule.
- Run it in an isolate. It only needs group names and counts, no database writes.
- Order: **Main** first, then groups in natural sort (so `S2` comes before `S10`), same as the chips.

---

## 5. Step 3 — Add / Edit form (P0)

### 5.1 Behavior

1. When the user picks or changes the **folder path**, call `detectGroups` (debounced, with a small spinner next to the path field).
2. If the result has **2 or more groups**, show the **Season posters** section under the main poster. Otherwise hide it.
3. Show one row per **subfolder** group (never for Main).
4. When the folder path changes, re-run detection. Keep any already-picked posters whose `group_key` still exists. Drop the rest from the form.

### 5.2 Layout

```
┌───────────────────────────────────────────────┐
│  Poster                                       │
│  [ main poster preview ]   [ Choose image ]   │   ← unchanged
│  [ Autofill from AniList ]                    │
├───────────────────────────────────────────────┤
│  Season posters (optional)                    │   ← only when 2+ groups
│  Seasons without a poster use the main poster │
│                                               │
│  [img] AOTs1 · 25 episodes   [Choose] [✕]     │
│  [img] AOTs2 · 12 episodes   [Choose] [✕]     │
│  [img] AOTs3 · 22 episodes   [Choose] [✕]     │
│  [img] AOTs4 · 28 episodes   [Choose] [✕]     │
└───────────────────────────────────────────────┘
```

- Each row: small 2:3 preview (placeholder when empty), the group label (use the group's `display_name` if it has one, otherwise the folder name) with its episode count, a **Choose image** button and a **Remove** button (visible only when a poster is set).
- Use the **same image picker** as the main poster. Accept the same formats.
- In **edit mode**, load existing season posters from the database and show them in their rows.

### 5.3 Saving (inside the existing save transaction)

For each season whose poster changed:

| User action | What to do |
|---|---|
| Picked a new image | Copy it into `userdata/thumbnails/` as `<animeId>_s_<random6>.<ext>`. Upsert the `episode_group` row and set `thumbnail_path`. After the transaction **commits**, delete the old file if there was one |
| Pressed Remove | Set `thumbnail_path = NULL`. After the commit, delete the old file |
| Did nothing | Leave it alone |

- **Reuse the existing thumbnail helper** (copy, downscale, naming). Do not duplicate that code.
- If anything fails, **roll back the transaction and delete any new files** written during this save, same as the main poster does today.
- On a **new** anime, insert the anime row first so `animeId` is known for the file names.

---

## 6. Step 4 — Detail page poster swap (P0)

The poster shown on the detail page becomes:

```
selectedGroup is a subfolder group AND has thumbnail_path  →  that season poster
otherwise (All chip, Main chip, or no season poster)       →  the main poster
```

- **Selecting a chip** updates the poster with a short fade (`AnimatedSwitcher`, about 200 ms).
- The **default selected chip** is already "the group of the last played episode", so the right poster shows immediately when the page opens.
- If the main poster is also missing, show the existing placeholder.
- Optional (P2): show the group's name under the title while a season is selected.

### Inline change (P1)

While a **subfolder** chip is selected, show a small **edit/camera icon** on the poster. Tapping it opens the image picker and saves that season's poster right away (same save rules as 5.3). This also covers season folders added later, without reopening the form.

---

## 7. Step 5 — Cleanup, backup, edge cases (P0)

| Situation | Behavior |
|---|---|
| **Delete an anime** | Collect every season poster path first (the database rows disappear through `ON DELETE CASCADE`), then delete those files together with the main poster |
| **Replace or remove a poster** | Delete the old file only after the database change has committed |
| **Backup and restore** | **No code change.** Season posters live in `thumbnails/` and their paths live in `library.sqlite`, both already in the zip. Just test it |
| **Poster file missing on disk** | Fall back to the main poster. Never crash |
| **Season folder renamed on disk** | It becomes a new `group_key`, so the old poster is no longer attached. Known limitation. The user can pick a poster for the new name. Keep the old file and row untouched |
| **Season folder removed** | Keep the row and its file. Nothing is shown for it |
| **Group display name changed** | No effect on posters (identity is `group_key`) |
| **Same image used for several seasons** | Allowed. Each selection is copied as its own file |
| **Library grid, Home page, cards** | Keep showing the **main** poster only |

---

## 8. Build order

| Step | Work | Done when |
|---|---|---|
| **1** | Migration to v4 and repository methods (`setGroupThumbnail`, `getGroupThumbnails`) | Migration test passes |
| **2** | `detectGroups` helper reusing scanner code | Unit test: root only, 1 subfolder, 4 subfolders, root plus subfolders |
| **3** | Form section: detection, rows, pickers, remove, edit mode loading | The AOT-style test folder shows 4 rows, a flat folder shows none |
| **4** | Save logic: copy, upsert, replace, remove, rollback | Saving, replacing and removing posters changes files in `thumbnails/` correctly |
| **5** | Detail page swap with fallback and fade, then the inline change button (P1) | Tapping chips switches posters, a season without a poster shows the main one |

Run the app after **every** step. Do not start the next step until the current one works.

---

## 9. Acceptance checklist

> Verified through the automated tests listed in section 12 plus the Windows Debug/Release launch checks. Interactive manual QA with real anime folders and native picker dialogs was not performed.

- [x] Folder `AOTs1..AOTs4`: the form shows exactly 4 season rows. A folder with only loose videos shows none.
- [x] A folder with one subfolder and no loose videos shows no season section (one group only).
- [x] Pick posters for seasons 1 to 3 and skip season 4. Save.
- [x] Detail page: chip AOTs1/2/3 show their own posters, **AOTs4 and All** show the main poster.
- [x] Edit the anime, change the poster of season 2, save: the old file is gone, the new one is shown.
- [x] Remove the poster of season 3: it falls back to the main poster and its file is deleted.
- [x] Change the folder path in the form: rows update, matching seasons keep their posters.
- [x] Delete the anime: **all** its poster files (main and seasons) are removed from `thumbnails/`.
- [x] Export a backup, wipe `userdata/`, import: season posters are back.
- [x] A simulated failure during save leaves no stray files and no half-saved data.
- [x] The migration test from a v3 database passes.

---

## 10. Out of scope

Automatic season posters from AniList, re-matching posters when a season folder is renamed, posters for the Main group, different posters on the library grid per season, posters on the player page.

---

## 11. Instructions for the building agent

1. Follow the **rules in section 2** and the **build order in section 8**. Change only what this document lists.
2. **Reuse** existing code: the scanner's grouping rule and the thumbnail copy/resize helper. Do not duplicate either.
3. Never modify the user's video files. Only app files in `userdata/` are written or deleted.
4. Keep file writes and database changes consistent: write new files first, commit the database, then delete old files.
5. If any requirement is ambiguous, choose the simplest option that fits section 2 and write the assumption in your notes.
6. After each step, write a 2–3 line note: what changed and how to test it.

---

## 12. Implementation notes

_Appended as each step is completed._

### Step 1 — Database v4 and repository methods

- Bumped `AppDatabase.schemaVersion` to 4, added nullable `episode_group.thumbnail_path`, and added the guarded migration `if (from >= 2 && from < 4)` (a v1 upgrade creates `episode_group` with the column already). Regenerated `database.g.dart`.
- Added `EpisodeRepository.setGroupThumbnail` (on-demand group-row upsert, natural re-ordering, validated `thumbnails/...` path, rejects Main) and `getGroupThumbnails`. Migration tests cover v1/v2/v3 → v4 and confirm all data survives with null poster paths; repository tests cover on-demand creation, ordering, update/clear and validation.
- How to test: `flutter test test/data/db test/data/repositories/episode_repository_test.dart`; open the app (existing v3 data migrates silently to v4) and confirm the library still loads.

### Step 2 — Season detection helper

- Added `lib/data/services/season_group_detector.dart` with `DetectedGroup`, `SeasonGroupDetector`, top-level `detectGroups(String folderPath)`, and the isolate-backed `IsolateSeasonGroupDetector` (plus `seasonGroupDetectorProvider`). The worker runs the existing `FolderScanWorker`, counts its `groupKey`s (no second grouping rule), returns only group key + video count, Main first then natural sort, and resolves to an empty list on missing folders, errors, timeouts, or cancellation.
- Tests in `test/data/services/season_group_detector_test.dart` cover root-only, one subfolder, four subfolders, root plus subfolders, nested folders, invalid/missing paths, read-only behavior, worker parsing/errors/timeout/cancellation.
- How to test: `flutter test test/data/services/season_group_detector_test.dart`; the app still opens normally (detector is not wired into the form until Step 3).

### Step 3 — Add/Edit form UI and detection

- Added `lib/features/anime_form/widgets/season_posters_section.dart` (one row per subfolder group with a 48×72 preview, video count, Choose/Change image and Remove) and `SeasonPosterDraft` in `anime_form_data.dart`. `AnimeFormPage` now debounces folder-path detection (350 ms, cancellable token), shows a small spinner beside the folder field, renders the Season posters section only when 2+ groups are detected (never a Main row), labels rows with the stored `display_name` or the folder name, loads existing posters in edit mode, and keeps/drops form drafts by surviving group keys when the path changes without touching the database or files. Saving these drafts is wired in Step 4.
- Tests in `test/features/anime_form/season_posters_form_test.dart` (plus `test/helpers/fake_season_group_detector.dart`, default-injected in `pumpTestApp`) cover the multi-season rows, flat/single/empty folders, debounce + spinner, pick/reject/remove, edit-mode loading with display names, folder-path changes and clearing the path.
- How to test: `flutter test test/features/anime_form/season_posters_form_test.dart`; open Add anime, pick a folder with several season subfolders and confirm the section appears with one row per subfolder; pick a flat folder and confirm it stays hidden.

### Step 4 — Safe poster saving and cleanup

- `ThumbnailStorageService.copyPoster(season: true)` writes `<animeId>_s_<random6>.<ext>`. `AnimeManagementService` now maps changed form drafts to `SeasonPosterChange` entries: new images are copied before the save transaction commits, the `episode_group` row is upserted with its `thumbnail_path` inside the transaction, and replaced/removed old files are deleted only after the commit. On failure the transaction rolls back, every file copied during that save is removed, and the old files and rows stay untouched. `deleteAnime` collects all season poster paths before the cascade delete and removes the main and season files afterwards; original anime folders/videos are never touched.
- Backup/restore needed no code change: the test suite confirms season posters survive export, clearing `userdata/`, and restore. Tests cover create/replace/remove/no-change, shared source images, failed-save rollback, anime deletion, season file naming, and the form save flows.
- How to test: `flutter test test/data/services/anime_management_service_test.dart test/data/services/thumbnail_storage_service_test.dart test/data/services/backup_service_test.dart test/features/anime_form/season_posters_form_test.dart`; in the app, pick season posters in the Add/Edit form and save, then replace/remove one and confirm old files disappear from `userdata/thumbnails/`, or delete the anime and confirm all its poster files are gone.

### Step 5 — Detail page poster switching and inline editing

- `AnimeDetailPage` now watches `episodeGroupsProvider` and shows the selected subfolder chip's season poster inside an `AnimatedSwitcher` (200 ms fade), falling back to the main poster for All, Main, a season without a poster, or a season poster file missing on disk; the existing placeholder is kept when neither poster exists. The default chip (last-played episode's group) is unchanged, and the Library grid, Home page and cards still use the main poster only.
- While a subfolder chip is selected, a small camera control (`detail-season-poster-edit`) appears on the poster. It reuses the existing image picker and `validatePosterSelection`, then calls the new `AnimeManagementService.setSeasonPoster`, which follows the Step 4 rules: copy as `<animeId>_s_<random6>.<ext>`, upsert the `episode_group` row, delete the replaced file only after the update commits, and remove the new copy if the update fails. The control is never shown for All or Main; removing a season poster stays in the Add/Edit form.
- Tests: `test/features/anime_detail/season_posters_detail_test.dart` covers chip switching/fallback, missing season files and the placeholder, inline control visibility, cancel/save, replacement cleanup and failed-save rollback; `test/data/services/anime_management_service_test.dart` covers `setSeasonPoster` success/replacement/failure.
- How to test: `flutter test test/features/anime_detail/season_posters_detail_test.dart`; open an anime with season posters, tap the season chips to see the poster fade/fallback, and use the camera button on a season chip to set or replace that season's poster.
