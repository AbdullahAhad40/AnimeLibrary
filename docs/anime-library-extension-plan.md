# Anime Library — Extension Plan (v2)

> **Episodes, seasons, a built-in player and automatic progress tracking.**
> This document contains **only the new additions**. The original plan (library, add/edit/delete, categories, Home tabs, AniList autofill, backup, theme) is assumed to be already built and working. Do not rebuild it, only change what is listed here.
>
> **Revision 2:** **MP4 is the priority playback format.** MKV is best effort only (the user can open those folders in VLC through the existing "Open in Explorer" button). Episodes also support **long-press multi-select** with bulk "mark watched / unwatched", like Mangayomi.

---

## 0. At a glance

| | |
|---|---|
| **Goal** | Turn Anime Library from a folder catalog into a complete local anime watcher, with no streaming and no network playback |
| **Stack** | Same as before: Flutter (Windows), Drift/SQLite, Riverpod, go_router. **New:** `media_kit` for playback (see 5.1) |
| **Video formats** | **MP4 is paramount.** MKV and others are best effort. MKV files are still listed and can be tracked manually, and watched in VLC through the existing Open in Explorer button |
| **New data** | Episodes, season groups, per-episode watch progress (down to the second) |
| **New pages** | Player page, **More** page (replaces Settings), Statistics page |
| **Changed pages** | Anime detail page (episode list), Home page (Continue Watching row), anime cards (progress badge) |
| **Unchanged** | "Open in Explorer" button, thumbnails, categories, favourites, Home tabs, backup zip, AniList autofill |
| **Realistic effort** | 4–6 working days with an agent, inside the 1 week target |
| **Biggest risk** | Getting the video player to build and play `.mp4` smoothly on Windows, including common anime encodes. Spike it first (Phase A) |

### Priority tags used in this document

| Tag | Meaning |
|---|---|
| **P0** | Must ship. The release is not usable without it |
| **P1** | Should ship. Big quality-of-life value, low risk |
| **P2** | Optional. Cut first if time runs out |

---

## 1. What changes in the product

```
BEFORE                                   AFTER
─────────────────────────────            ──────────────────────────────────
Anime = a record + a folder path    →    Anime = a record + a scanned list of episodes
Episode count = a manual number     →    Watched count = automatic, from the player
Open folder in Explorer only        →    Play inside the app, resume where you stopped
Settings page                       →    More page (logo, categories, stats, backup, settings)
```

The app is still **local-only**: it never streams, downloads, or touches the files except to read them and play them.

---

## 2. Episode scanner v2 (P0)

The old scanner only **counted** video files. The new scanner **lists** them, groups them by season folder, and keeps them in sync with the database.

### 2.1 Grouping rule (the "season filter")

Take the anime's `folder_path` as the root. For every video file found anywhere under it:

| File location | `group_key` |
|---|---|
| Directly inside the root folder | `''` (empty), displayed as **Main** |
| Inside a first-level subfolder (at any depth below it) | The **name of that first-level subfolder** |

Example for `D:\Anime\Attack on Titan\`:

```
Attack on Titan/
├─ AOTs1/            → group "AOTs1"  (24 episodes)
│   └─ 01.mkv ...
├─ AOTs2/            → group "AOTs2"  (12 episodes)
├─ AOTs3/            → group "AOTs3"
│   └─ Part 2/       → still group "AOTs3" (deeper folders are flattened into their first-level parent)
├─ AOTs4/            → group "AOTs4"
└─ OVA.mkv           → group "" shown as "Main"
```

Rules:

- **Filter chips appear only if there are 2 or more groups.** One group means a plain list with no chips.
- Groups are ordered by **natural sort** (so `S2` comes before `S10`), with **Main** first.
- Group chips show the count: `AOTs1 · 24`.
- The user can give a group a **display name** (long-press a chip → Rename), e.g. `AOTs1` → `Season 1`. This only changes the label, never the folder. Stored in `episode_group.display_name`.
- First-level only keeps this predictable. Deeper season detection is out of scope.

### 2.2 Video extensions

One shared constant for the scanner. **Every** extension below is listed and counted, even if the built-in player is not guaranteed to play it (see 5.1):

```
.mkv .mp4 .avi .mov .wmv .flv .webm .m4v .ts .m2ts .mpg .mpeg .ogm
```

Ignore everything else, including unfinished downloads such as `.part`, `.!qB`, `.crdownload`, `.aria2`.

### 2.3 Episode ordering and numbering

1. **Natural sort** on file name, so `ep2` comes before `ep10`. Write a small comparator that splits digits from text and compares digit runs numerically. Case-insensitive.
2. **Try to parse an episode number** for each file. Strip noise first, then match patterns in this order:

| Order | Pattern (case-insensitive) | Example |
|---|---|---|
| 1 | `S\d+E(\d+)` | `S01E05` → 5 |
| 2 | `\bE(?:P)?\.?\s?(\d{1,4})\b` | `EP12`, `E12` → 12 |
| 3 | `\s-\s(\d{1,4})(?:v\d)?\b` | `Show - 07 [1080p]` → 7 |
| 4 | `\[(\d{1,4})\]` | `[Group] Show [07]` → 7 |
| 5 | last standalone 1–4 digit number | `Show 07.mkv` → 7 |

   **Noise to remove before parsing** (otherwise `1080` gets read as an episode): resolution tokens (`480p 720p 1080p 2160p 4k`), codecs (`x264 x265 h264 hevc av1 10bit`), audio (`aac flac dts`), hashes in brackets like `[A1B2C3D4]`, and years `19xx/20xx` in parentheses.

3. `episode_number` is **nullable**. If parsing fails for some files in a group, fall back to pure natural sort of file names for that group.
4. Store the final order as `sort_index` (0-based, per group).

### 2.4 Extras detection (P2)

Mark `is_extra = 1` when the name contains (word-bounded, case-insensitive): `NCOP`, `NCED`, `creditless`, `trailer`, `PV`, `CM`, `sample`, `menu`, `preview`, `extra`, `special` is **not** an extra (specials are real episodes). Extras are hidden by default and shown with the "Show extras" toggle. They are excluded from watched statistics.

### 2.5 Sync algorithm (the important part)

Rescanning must **never lose watch progress**. Run it in an isolate, then apply the result in **one DB transaction**:

1. Scan the folder. Result per file: `rel_path`, `file_name`, `file_size`, `group_key`.
2. Load existing `episode` rows for this anime.
3. **Match by `rel_path`** (case-insensitive, forward slashes). Matched → keep the row, update `file_size`, clear `is_missing`.
4. **Rename detection:** for leftover existing rows and leftover scanned files, match when `file_size` is equal **and** `file_name` or `group_key` matches and the candidate is unique. Matched → update `rel_path`, keep progress.
5. Leftover scanned files → **insert** as new episodes.
6. Leftover existing rows → set `is_missing = 1`. **Do not delete** (the drive may just be disconnected). Offer a "Remove missing entries" action on the detail page.
7. Recompute `episode_number` and `sort_index` for the affected groups.
8. Update `anime.video_count` (count of non-missing, non-extra episodes) and `last_scanned_at`, so the existing library grid's red **"No episodes"** chip keeps working.

**When to run a sync:** after saving an anime, when opening its detail page (if `scan_on_open` is on), on the manual re-scan button, and via **More → Settings → Scan all library** (see section 6.4). Never block the UI; show a thin progress bar.

> **Why `rel_path` and not the full path?** When the user re-links a moved anime folder, every episode and its progress stays valid, because only `anime.folder_path` changes.

---

## 3. Database changes (P0)

Bump Drift `schemaVersion` from 1 to **2** with a proper migration (`m.createTable(...)`). Add a migration test that opens a v1 database and upgrades it.

```sql
CREATE TABLE episode (
  id              INTEGER PRIMARY KEY AUTOINCREMENT,
  anime_id        INTEGER NOT NULL REFERENCES anime(id) ON DELETE CASCADE,
  group_key       TEXT    NOT NULL DEFAULT '',   -- first-level subfolder name, '' = root
  rel_path        TEXT    NOT NULL,              -- relative to anime.folder_path, forward slashes
  file_name       TEXT    NOT NULL,
  file_size       INTEGER NOT NULL DEFAULT 0,
  episode_number  REAL,                          -- parsed, nullable (REAL allows 5.5)
  sort_index      INTEGER NOT NULL DEFAULT 0,
  is_extra        INTEGER NOT NULL DEFAULT 0,
  duration_ms     INTEGER,                       -- filled the first time it is played
  position_ms     INTEGER NOT NULL DEFAULT 0,    -- resume point
  is_watched      INTEGER NOT NULL DEFAULT 0,
  last_played_at  TEXT,                          -- ISO 8601
  is_missing      INTEGER NOT NULL DEFAULT 0,
  created_at      TEXT    NOT NULL,
  UNIQUE (anime_id, rel_path)
);
CREATE INDEX idx_episode_anime       ON episode(anime_id, group_key, sort_index);
CREATE INDEX idx_episode_last_played ON episode(last_played_at DESC);

CREATE TABLE episode_group (
  anime_id     INTEGER NOT NULL REFERENCES anime(id) ON DELETE CASCADE,
  group_key    TEXT    NOT NULL,
  display_name TEXT,                              -- optional label, e.g. "Season 1"
  sort_order   INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (anime_id, group_key)
);
```

### Impact on existing columns

| Existing column | New behavior |
|---|---|
| `anime.video_count` | Kept in sync by the scanner (see 2.5, step 8) |
| `anime.episode_current` | **Retired.** Watched count is now computed. Remove the field from the add/edit form but keep the column to avoid a risky migration |
| `anime.episode_total` | Kept as optional metadata (AniList). Shown as "Aired: 25" when it differs from the number of files found |
| `anime.watch_status` | Can now update automatically (see 4.4) |

### New settings keys (in the existing `setting` table)

| Key | Default | Meaning |
|---|---|---|
| `watched_threshold` | `90` | Percent of the episode after which it counts as watched |
| `auto_update_status` | `1` | Auto-set watch status from progress |
| `autoplay_next` | `1` | Start the next episode when one ends |
| `resume_mode` | `auto` | `auto` resumes silently, `ask` shows a dialog |
| `scan_on_open` | `1` | Sync episodes when opening an anime |
| `show_extras` | `0` | Show episodes marked as extras |
| `seek_step_sec` | `10` | Arrow key / button seek step |
| `skip_step_sec` | `85` | The "skip intro" jump button |
| `default_speed` | `1.0` | Starting playback speed |
| `hwdec` | `auto` | `auto` or `off` (hardware decoding) |
| `pref_audio_lang` | `jpn` | Preferred audio language code |
| `pref_sub_lang` | `eng` | Preferred subtitle language code |
| `volume` | `100` | Remembered volume (0–100) |

---

## 4. Episode list on the Anime detail page (P0)

The existing detail page (poster, description, categories, status, "Open in Explorer", re-scan) stays. Add the episode section **below** it.

### 4.1 Layout

```
┌───────────────────────────────────────────────────────┐
│  [poster]   Attack on Titan                    ★  ⋮   │
│             Watching · Action, Shonen                 │
│             Watched 31 / 87 episodes   ▓▓▓░░░░░░░     │
│             [ ▶ Continue · AOTs2 · Episode 07 ]       │   ← main action
│             [ Open in Explorer ]  [ Re-scan ]         │
├───────────────────────────────────────────────────────┤
│  Description ...                                      │
├───────────────────────────────────────────────────────┤
│  ( All · 87 ) ( Season 1 · 25 ) ( AOTs2 · 12 ) ...    │   ← group chips (only if 2+ groups)
│  Filter: All ▾    Sort: 1 → N ⇅        87 episodes    │
│  ┌─────────────────────────────────────────────────┐  │
│  │ E01  [AOT] S01E01 - To You, in 2000 Years.mkv  ✓│  │   ← watched row is dimmed
│  │ E02  [AOT] S01E02 - That Day.mkv               ✓│  │
│  │ E07  [AOT] S01E07 - Small Blade.mkv    18:22 ▓▓░│  │   ← in progress: thin bar + time
│  │ E08  [AOT] S01E08 - I Can Hear...mkv            ○│  │
│  └─────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────┘
```

### 4.2 Behavior

- **Rows:** show the **file name** (without extension) as the main text, an `E##` badge when a number was parsed, file size and duration (duration only after the first play) as secondary text.
- **Tap a row** → opens the player at the resume point. In selection mode it toggles the selection instead (see 4.5).
- **Long-press a row** → enters **selection mode** (see 4.5). Right-click does the same on desktop.
- **Trailing icon:** check = watched, empty circle = unwatched. Tapping it toggles watched for that one row.
- **In-progress rows:** thin progress bar under the row plus `mm:ss` of the resume point.
- **Row menu (three-dot button on the right, P1):** Open with default player (for example VLC) · Show file in Explorer · Reset progress.
- **Filter menu:** All / Unwatched / Watched / In progress. **Sort toggle:** ascending or descending.
- **Group chips:** the **All** chip lists every group in order. Default selection is the group of the last played episode, otherwise the first group.
- **Missing files** (`is_missing = 1`): grey row with an orange "File missing" label, not tappable.
- **Header counts:** `watched / total` counts non-missing, non-extra episodes across **all** groups. The progress bar uses the same numbers.
- Use a **lazy list** (`ListView.builder` or slivers). Anime with 1000+ episodes must scroll smoothly.

### 4.3 "Continue" button logic

| Situation | Button label and action |
|---|---|
| An episode has progress and is not watched | **Continue · {group} · Episode N** → resume the most recently played such episode |
| No progress, some unwatched episodes | **Start · {group} · Episode N** → first unwatched in order (groups in order, then episode order) |
| Everything watched | **Watch again** → first episode from the start |
| No episodes at all | Hidden. The red **No episodes** state from the original plan is shown |

### 4.4 Automatic tracking rules

- An episode becomes **watched** when `position / duration >= watched_threshold` (default 90 percent), or when playback reaches the end.
- Once watched, it stays watched unless the user marks it unwatched (rewatching does not unwatch it).
- Reopening a **watched** episode starts from **0:00**. Reopening an **in-progress** episode resumes from its saved position (if the position is under 5 seconds, start from 0).
- **Auto status** (when `auto_update_status` is on): `none` → `watching` on the first played episode; → `completed` when all non-extra episodes are watched. Never overwrite `dropped` automatically.
- Episodes watched **outside the app** (for example MKV files watched in VLC) are not tracked automatically. Use multi-select (4.5) to mark them.

### 4.5 Multi-select and bulk marking (P0, Mangayomi style)

**Entering and leaving**

- **Long-press** (or right-click) a row → selection mode starts with that row selected.
- In selection mode, **tapping a row toggles it**. Tapping never opens the player until selection mode ends.
- The top bar becomes a **contextual bar**: close button, "N selected", **Select all**, **Invert selection**. A **bottom action bar** appears.
- Leave selection mode with the close button, Esc, the back button, or by deselecting the last row.
- Desktop extras (P1): **Ctrl+click** toggles, **Shift+click** selects a range, **Ctrl+A** selects all.

**Scope rules**

- Selection works on the rows currently visible (current group chip plus current filter and sort).
- **Select all** selects every visible row that is not marked missing. Missing-file rows cannot be selected.
- Selection is cleared when the user changes the group chip or the filter.

```
┌───────────────────────────────────────────────────────────┐
│  ✕   3 selected                     [ Select all ] [ Invert ]│   contextual top bar
├───────────────────────────────────────────────────────────┤
│  ☑  E05  [AOT] S01E05 - First Battle.mkv                  │
│  ☑  E06  [AOT] S01E06 - The World the Girl...mkv          │
│  ☑  E07  [AOT] S01E07 - Small Blade.mkv                   │
│  ☐  E08  [AOT] S01E08 - I Can Hear His Heartbeat.mkv      │
├───────────────────────────────────────────────────────────┤
│   [ ✓ Mark watched ]   [ ○ Mark unwatched ]   [ ⋮ More ]  │   bottom action bar
└───────────────────────────────────────────────────────────┘
```

**Actions**

| Action | Effect |
|---|---|
| **Mark watched** | `is_watched = 1`, `position_ms = 0` for every selected episode. `last_played_at` is **not** changed, so bulk marking never creates Continue Watching entries |
| **Mark unwatched** | `is_watched = 0`, `position_ms = 0` for every selected episode |
| **More → Mark previous as watched** | Only enabled when exactly one row is selected. Marks all episodes before it, in the current group's order, as watched |
| **More → Reset progress** | Clears the resume position of the selected episodes without touching their watched flag |

**After any bulk action**

- Apply all changes in **one transaction**.
- Refresh the header counts (`watched / total`), the group chip counts, the anime card chip and the auto watch status (rules in 4.4).
- Show a snackbar such as "5 episodes marked as watched" with an **Undo** action (P1). Undo restores the previous values from an in-memory snapshot taken before the change.
- Exit selection mode.

---

## 5. Built-in video player (P0)

### 5.1 Technology and format policy

**Format priority**

| Format | Policy |
|---|---|
| **`.mp4`** | **Paramount (P0).** Must play smoothly and reliably, including common anime encodes (H.264 and HEVC, 8-bit and 10-bit, AAC audio) |
| `.mkv` | **Best effort, not an acceptance criterion.** If it plays, great. If not, the app shows a friendly error and the user opens the folder in VLC with the existing **Open in Explorer** button (or the **Open with default player** row action) |
| `.avi .mov .webm .wmv .flv .m4v .ts .m2ts .mpg .mpeg .ogm` | Best effort |

Every format above is still **scanned, listed and counted** whether or not the in-app player can play it. Episodes watched outside the app are tracked manually with multi-select (4.5).

**Engine: `media_kit` (libmpv based), recommended.** Flutter's stock `video_player` package has no Windows implementation by itself, and the usual Windows backend for it (`video_player_win`, built on Media Foundation) typically fails on 10-bit H.264 and HEVC, which are very common in anime MP4 files. `media_kit` handles those, and MKV comes for free. It also supports hardware decoding, embedded subtitles (including styled ASS), multiple audio tracks and speed control, and it is the engine family Mangayomi uses.

**Accepted fallback:** if `media_kit` causes build trouble, the agent may use Flutter's `video_player` API with the **`fvp`** backend instead (it plugs into the standard `video_player` API on Windows). The controls overlay in 5.2 stays the same, but the audio and subtitle track menus may be simpler or dropped. Do **not** use `video_player_win` for this app. Check package compatibility in the current documentation before choosing.

Add to `pubspec.yaml`:

```yaml
media_kit: ^1.1.10
media_kit_video: ^1.2.4
media_kit_libs_windows_video: ^1.0.9
```

(Use the latest versions at build time and follow the package README, since version numbers move.)

Setup notes for the agent:

- Call `MediaKit.ensureInitialized();` in `main()` before `runApp`.
- Windows plugin builds need **Developer Mode** enabled in Windows (for symlinks) and the Visual Studio C++ workload that the project already requires.
- The first build downloads the libmpv binaries, so it needs internet access.
- Expect the release folder to grow by roughly 30–60 MB. That is normal.

Minimal core:

```dart
final player = Player();
final controller = VideoController(player);

await player.open(Media(filePath, start: resumePosition), play: true);

// In the widget tree:
Video(controller: controller, controls: NoVideoControls); // we draw our own controls

// Useful streams: player.stream.position / duration / playing / completed / buffering / tracks / track
// Useful calls:   player.seek(d) / setRate(r) / setVolume(0..100) / playOrPause()
//                 player.setAudioTrack(t) / setSubtitleTrack(t)
```

Optional mpv properties (via `(player.platform as NativePlayer).setProperty(...)`): `hwdec` = `auto-safe`, `sub-auto` = `fuzzy` (auto-load matching external `.srt/.ass` files in the same folder).

### 5.2 Player page (route `/player/:episodeId`)

- Full-screen in-app page, black background (AMOLED), video letterboxed in the middle.
- Controls are **auto-hidden after 3 seconds** of no mouse movement (cursor hides too). Mouse move or click shows them.
- Build the controls as an overlay in the app's own Material 3 style, modeled on Mangayomi.

```
┌─────────────────────────────────────────────────────────────┐
│  ←   Attack on Titan                                  CC ⋮ │  top bar
│      Season 1 · E07  –  Small Blade.mkv                     │
│                                                             │
│                                                             │
│               [ ⏮ ]     [  ⏯  ]     [ ⏭ ]                 │  center
│                                                             │
│                                                             │
│  18:22  ━━━━━━━━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  -05:48    │  seek bar
│  1.0x     Fit ▾     🔊 ━━●━━     Audio/Subs     +85s    ⛶   │  bottom row
└─────────────────────────────────────────────────────────────┘
```

**Controls (P0 unless tagged):**

| Control | Behavior |
|---|---|
| Back arrow | Saves progress, stops playback, returns to the detail page |
| Title area | Anime title, group name, episode label and file name |
| Play / pause | Center large button, also Space |
| Previous / next episode | Within the current **group + current filter order**. Disabled at the ends |
| Seek bar | Draggable, shows elapsed and remaining time. Shows a time tooltip while dragging |
| Speed | 0.5x, 0.75x, 1x, 1.25x, 1.5x, 2x (P1: custom values) |
| Fit / aspect | Fit, Fill (crop), Stretch (P1) |
| Volume | Slider plus mute, remembered between sessions |
| Audio / Subtitles menu | Lists tracks from the file (language and title), plus "Off" for subtitles. Pre-select by `pref_audio_lang` / `pref_sub_lang` when present |
| Skip button | Jumps forward `skip_step_sec` (default 85 s), the classic "skip opening" |
| Fullscreen | Toggle through `window_manager` (`setFullScreen`). Esc exits fullscreen first, then goes back |
| Resume toast | On auto-resume show "Resumed from 18:22" with a **Start over** action (P1) |

**Keyboard and mouse (desktop essentials, P0):**

| Input | Action |
|---|---|
| Space or K | Play / pause |
| Left / Right | Seek back / forward by `seek_step_sec` |
| Up / Down | Volume +5 / -5 |
| M | Mute |
| F or double-click | Fullscreen |
| Esc | Exit fullscreen, else go back |
| N / P | Next / previous episode |
| `[` and `]` | Speed down / up |
| S | Skip forward (`skip_step_sec`) |
| Mouse wheel | Volume |
| Single click on video | Show / hide controls (P1: pause on click) |

### 5.3 Progress tracking (P0)

- **Save every 5 seconds** while playing (throttled write of `position_ms`, `duration_ms`, `last_played_at`).
- **Also save on:** pause, seek end, leaving the page, window close, and app exit. Hook window close with `window_manager`'s `onWindowClose` so a quit during playback is not lost.
- Evaluate the **watched threshold** on every save (see 4.4). When the episode flips to watched, also update the anime's auto status.
- On `player.stream.completed`: mark watched, then if `autoplay_next` is on and a next episode exists, show a **5-second "Next episode" countdown** with Cancel (P1), then open it. On the last episode, return to the detail page.
- Store `duration_ms` the first time the duration is known. This feeds the statistics.

```dart
Timer? _saveTimer;

void _startAutoSave() {
  _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _persist());
}

Future<void> _persist() async {
  final dur = player.state.duration;
  if (dur == Duration.zero) return;               // not loaded yet
  await episodeRepo.saveProgress(
    episodeId: episode.id,
    positionMs: player.state.position.inMilliseconds,
    durationMs: dur.inMilliseconds,
    thresholdPercent: settings.watchedThreshold,
  );
}
// Also call _persist() in pause handler, seek end, dispose(), and the window close hook.
```

### 5.4 Player edge cases

- File deleted or drive disconnected when tapping an episode → friendly dialog "This file can't be found", offer **Re-scan**. Never crash.
- File fails to open (unsupported format such as some MKV files, bad codec, or corrupt file) → friendly error panel inside the player: "This file can't be played in the app" with **Open with default player**, **Show in Explorer** and **Back**. Never crash, and never mark the episode as watched because of a failed open.
- **Open with default player** launches the file in the user's default app (for example VLC): `Process.run('explorer.exe', [filePath])` opens a file with its associated program. Verify on a path with spaces.
- Only one player instance at a time. Opening another episode replaces the current one.
- Make sure `dispose()` stops the player and releases it (no audio continuing after leaving the page).
- 10-bit, HEVC and AV1 files: keep `hwdec=auto-safe` so they fall back to software decoding if the GPU cannot handle them.
- Never write to or modify the video files.

### 5.5 Out of scope for the player

Network streaming, torrents, subtitle downloading, thumbnails on the seek bar, Picture-in-Picture, casting, filters/shaders, playlists across different anime.

---

## 6. New "More" page (replaces Settings) (P0)

Navigation rail becomes **Home · Anime · More**. The old Settings destination is removed, and everything in it moves inside More.

### 6.1 Layout (Mangayomi-style list)

```
┌ More ────────────────────────────────────────────┐
│                                                  │
│            [ Anime Library logo ]                │  ← transparent logo image, ~140 px wide
│              アニメライブラリ  v2.0.0            │
│ ──────────────────────────────────────────────── │
│  🏷  Categories            Genres and custom      │
│  📊  Statistics            Numbers about your...  │
│  💾  Backup & restore      Export or import zip   │
│ ──────────────────────────────────────────────── │
│  ⚙  Settings              Theme, library, tracking│
│  ▶  Player settings       Minimal playback options│  (P2)
│ ──────────────────────────────────────────────── │
│  ℹ  About                  Version, data folder   │
└──────────────────────────────────────────────────┘
```

- Use `ListTile` rows with a leading icon, title, one-line subtitle and a trailing chevron. Section dividers as above.
- **Header:** the approved transparent logo `anime-library-logo-v3-transparent.png`. Copy it to `assets/branding/anime-library-logo.png` and register it in `pubspec.yaml`. Show the version under it (read from `package_info_plus`).
- Routes: `/more`, `/more/categories`, `/more/stats`, `/more/backup`, `/more/settings`, `/more/player`, `/more/about`.

### 6.2 Categories page (moved)

Move the existing category manager here unchanged: add, rename, delete (with confirm and "removed from N anime"), reorder. Since this holds both **genres and custom categories**, add a short helper line at the top: "Categories appear as options when adding or editing an anime". Optional (P2): a **Quick add genres** button that inserts a standard genre set in one tap (Action, Adventure, Comedy, Drama, Fantasy, Horror, Mystery, Romance, Sci-Fi, Slice of Life, Sports, Supernatural, Shonen, Seinen, Isekai) while skipping names that already exist.

### 6.3 Statistics page (P1)

A scrollable grid of **number cards** (big number, small label), grouped in sections. No charts required. Everything is computed with plain SQL on the existing tables.

| Section | Numbers |
|---|---|
| **Library** | Total anime · Favourites · Watching · Completed · Dropped · No status · Folders missing · Anime with no episodes |
| **Episodes** | Total episodes · Watched · In progress · Unwatched · Percent watched |
| **Time** | Time watched · Runtime of played episodes (see note) |
| **Organization** | Categories · Home tabs · Anime per category (list, sorted high to low) |
| **Top** | Top 5 anime by watched episodes (title and count) |
| **Storage** | Database size · Thumbnails count and total size |

> **Honest note on time stats:** episode duration is only known **after an episode has been played** (the scanner does not read video metadata). So "Time watched" is exact, but "total library runtime" would be misleading. Label it **"Runtime of played episodes"** and do not show a full-library runtime. If durations are ever needed for every file, bundle `ffprobe` later.

Reference queries (all ignore missing files and extras):

```sql
-- Episodes
SELECT COUNT(*)                                    AS total,
       SUM(is_watched)                             AS watched,
       SUM(CASE WHEN is_watched=0 AND position_ms>0 THEN 1 ELSE 0 END) AS in_progress,
       SUM(CASE WHEN is_watched=0 AND position_ms=0 THEN 1 ELSE 0 END) AS unwatched
FROM episode WHERE is_missing=0 AND is_extra=0;

-- Time watched in ms (full duration for watched, position for in-progress)
SELECT COALESCE(SUM(CASE WHEN is_watched=1 THEN COALESCE(duration_ms,0) ELSE position_ms END),0)
FROM episode WHERE is_missing=0 AND is_extra=0;

-- Anime per status
SELECT watch_status, COUNT(*) FROM anime GROUP BY watch_status;

-- Anime per category
SELECT c.name, COUNT(ac.anime_id) AS n
FROM category c LEFT JOIN anime_category ac ON ac.category_id=c.id
GROUP BY c.id ORDER BY n DESC;

-- Top 5 by watched episodes
SELECT a.title, COUNT(*) AS watched
FROM episode e JOIN anime a ON a.id=e.anime_id
WHERE e.is_watched=1 AND e.is_missing=0 AND e.is_extra=0
GROUP BY a.id ORDER BY watched DESC LIMIT 5;
```

Format durations as `3d 4h`, `12h 30m`, or `45m` depending on size. Pull to refresh recomputes. Cards are not tappable in v2.

### 6.4 Settings page (P0, small)

| Group | Options |
|---|---|
| **Appearance** | Theme mode (System / Light / Dark) · Use Windows accent color |
| **Library** | Check folders at startup · Scan episodes when opening an anime · Show extras · **Scan all library** button (progress bar, throttled to 2 folders at a time, with a Cancel button) |
| **Tracking** | Mark as watched at **[ 90 ]%** (slider 70–100) · Auto-update watch status · Autoplay next episode · Resume mode (Automatic / Ask) |

Keep it short. Do not add more options than these.

### 6.5 Backup & restore (moved, tiny change)

Move the existing page here. No logic change is needed because episodes and progress live inside `library.sqlite` and the zip already contains it. Add one line of help text: "Watch progress is included. If your anime folders moved, re-link them and progress is kept."

### 6.6 Player settings (P2, skip if short on time)

Only the minimum. If time is tight, **hard-code the defaults** from the settings table and skip this page entirely.

| Option | Control |
|---|---|
| Seek step | 5 / 10 / 20 / 30 seconds |
| Skip button length | 60 / 85 / 90 seconds |
| Default speed | 0.75x to 2x |
| Hardware decoding | Auto / Off |
| Preferred audio language | Dropdown (Japanese, English, ...) |
| Preferred subtitle language | Dropdown (English, ..., Off) |
| Remember volume | Switch |

---

## 7. Changes to existing screens

### 7.1 Anime cards (library, Home)

- Add a small **progress chip** bottom-left: `12/25` (watched / episodes found). Hide it when there are no episodes.
- Keep the existing badges (favourite, **No episodes** in red, **Folder missing** in orange).
- Optional (P2): a 3 px progress bar at the very bottom edge of the poster.

### 7.2 Home page (P1)

- Add a **Continue Watching** row **above** the tabs: horizontal list of the last 10 anime by `last_played_at`, each showing poster, title, `Group · Episode N`, and a progress bar of the current episode. Tap → resumes directly in the player.
- Hide the row when nothing has been played yet.
- Favourites and custom tabs stay exactly as they are.

### 7.3 Add / Edit form

- Remove the **Current episode** field (retired).
- Everything else, including **Total episodes**, stays.

### 7.4 Library filters (P2)

Optional filter additions: **Has unwatched episodes**, **In progress**.

---

## 8. New folders and files (suggested)

```
lib/
├─ data/
│  ├─ db/tables/episode.dart, episode_group.dart       # new tables + migration 1→2
│  ├─ repositories/episode_repo.dart, stats_repo.dart
│  └─ services/
│     ├─ episode_scanner.dart        # isolate scan + grouping + number parsing
│     ├─ episode_sync.dart           # diff against DB, rename detection
│     └─ natural_sort.dart
├─ features/
│  ├─ anime_detail/episode_list/     # chips, filters, rows, continue button
│  ├─ player/                        # player_page, controls overlay, shortcuts, track menus
│  ├─ more/                          # more_page, about
│  ├─ stats/
│  └─ settings/                      # trimmed to the options in 6.4 (+ player settings P2)
└─ assets/branding/anime-library-logo.png
```

---

## 9. Build order (follow strictly)

The order is chosen so the riskiest part (the player) is proven early and every phase leaves a runnable app.

| Phase | Work | Done when | Time |
|---|---|---|---|
| **A. Player spike** | Add `media_kit`, build a throwaway page that opens `.mp4` files by path (an 8-bit H.264 one, plus a 10-bit or HEVC one if available). Also try one `.mkv` for information only | The `.mp4` files play with sound on a clean `flutter run -d windows` and in a release build. The MKV result is written down but does not block anything | 1–2 h |
| **B. Data and scanner** | Migration to v2, episode tables, scanner with grouping, numbering, sync algorithm, unit tests | Tests cover: root files, 4 season folders, nested folders, rename detection, missing files, natural sort | 1 day |
| **C. Episode UI** | Episode list, group chips, filters, sort, watched toggles, **long-press multi-select with bulk mark watched / unwatched**, row menu, header counts, Continue button | AOT-style test folder shows 4 chips with correct counts and order, and long-press selects rows and bulk marking updates the counts | 1 day |
| **D. Player v1** | Real player page, resume, 5 s autosave, watched threshold, previous/next, fullscreen, keyboard shortcuts | Quit mid-episode, reopen, and it resumes within 5 seconds of where it stopped | 1 day |
| **E. Player polish** | Mangayomi-style overlay, auto-hide, tracks menu, speed, skip button, autoplay countdown, error states | All keys in 5.2 work, missing-file dialog works | 0.5–1 day |
| **F. Integration** | Progress chip on cards, Continue Watching row, auto status | Watching an episode updates the card, Home row and detail header instantly | 0.5 day |
| **G. More page** | New navigation, More page with logo, move Categories and Backup, trimmed Settings, Statistics, About | Old Settings route is gone, every old feature is still reachable | 0.5–1 day |
| **H. QA and release** | Test plan in section 10, performance pass, release build, portable zip | All acceptance checks pass on a clean PC | 0.5–1 day |

### If time runs short, cut in this order

1. Player settings page (P2): hard-code defaults
2. Extras detection (P2)
3. Quick add genres, extra library filters, poster progress bar (P2)
4. Resume toast and "Next episode" countdown (P1): autoplay can start instantly
5. Statistics page: keep only Library and Episodes sections

Never cut: scanner with groups, episode list, **multi-select bulk marking** (MKV episodes watched in VLC depend on it), MP4 player with resume and autosave, the More page restructure.

---

## 10. Testing and acceptance

**Unit tests**

- Scanner on temp trees: root-only, multi-season, nested folders, empty folders, non-video files, unreadable folder.
- Number parser: `S01E05`, `EP12`, `[Group] Show - 07 [1080p]`, `Show 07 (BD 1080p x265)` must give 7, not 1080 or 265.
- Natural sort: `ep2` before `ep10`, `S2` before `S10`.
- Sync: rename detection keeps progress, deleted file becomes missing, re-added file clears missing, re-link keeps all progress.
- Watched threshold and auto status transitions (including "never overwrite dropped").
- Bulk mark watched / unwatched: one transaction, correct counts, missing rows excluded, "mark previous" respects group order, undo restores the old values.
- Migration v1 → v2 keeps all existing data.

**Manual test checklist**

- [ ] An `.mp4` plays with sound (test an 8-bit H.264 file and, if available, a 10-bit or HEVC one). Audio and subtitle menus open without errors.
- [ ] An `.mkv` either plays or shows the friendly error with **Open with default player** and **Show in Explorer**. It never crashes the app and is never marked watched by a failed open.
- [ ] Try one `.avi` and one `.webm` (best effort only).
- [ ] Long-press an episode: selection mode starts. Select several, **Mark watched**, and the header count, chip counts and card chip update. **Mark unwatched** reverses it. Undo works.
- [ ] Esc, the close button and deselecting the last row all leave selection mode.
- [ ] Close the app with the window X during playback, reopen, and it resumes.
- [ ] Watch past 90 percent: row shows watched, header count increases, card chip updates.
- [ ] Rename an episode file in Explorer, press Re-scan: progress is preserved.
- [ ] Unplug or rename the anime folder: missing banner shows, nothing crashes, re-link restores all progress.
- [ ] Anime with 500+ episodes scrolls smoothly and opens quickly.
- [ ] Export backup, wipe `userdata/`, import: episodes and progress are back.
- [ ] Light and AMOLED themes both look right on the player controls, More page and statistics.

---

## 11. Edge cases checklist

- Same file name in two different season folders (unique by `rel_path`, so fine).
- Duplicate quality versions of one episode (720p and 1080p): list both, no de-duplication in v2.
- A folder with videos only in a deep subfolder: group is its first-level parent.
- Files being downloaded or locked by another program: still listed if the extension matches.
- Very long paths, Unicode names and special characters (`[ ] ( ) # %`): pass paths to the player as plain file paths, not hand-built URLs.
- A file replaced by a better version with the same name: keep progress, refresh `file_size`, keep stored duration until it is played again.
- Drive letters differ after restoring a backup on another PC: anime show "Folder missing", re-link fixes everything at once.

---

## 12. Out of scope for this release

Network streaming, downloading, torrents, subtitle search, video thumbnails, Picture-in-Picture, casting, transcoding, per-anime audio/subtitle memory, watch history page (the Continue Watching row covers the basic need), cloud sync, non-Windows platforms.

**Good next ideas later:** a full History page, per-anime remembered audio and subtitle track, episode thumbnails with `ffprobe`, "mark season as watched" in one tap, and a mini player.

---

## 13. Instructions for the building agent

1. Treat the original plan as **done**. Change only what this document lists, and keep the app runnable after every phase.
2. Follow the phase order in section 9. **Phase A (player spike) comes first.** If **MP4** playback fails on Windows, stop and report the exact error before building anything else. MKV failing is acceptable: it must only show the friendly error described in 5.4, and MKV files must still be scanned, listed and markable.
3. Never modify, move or delete the user's video files. Read and play only.
4. Never lose watch progress: sync by diffing, never delete-and-reinsert episodes.
5. All folder scanning and DB bulk work runs off the UI thread. Write episodes in batches inside one transaction.
6. Keep everything in `userdata/library.sqlite` so the existing backup keeps working. No new storage locations.
7. Verify `media_kit` API details (constructor parameters, stream names) against the version's current documentation before coding, since APIs change between releases.
8. Keep code readable and simple. The owner is a beginner and will read it.
9. After each phase, write a 3–5 line note: what changed, how to test it, any assumptions made.
