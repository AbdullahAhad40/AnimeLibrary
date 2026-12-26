# Phase 10 Plan — Video Player Improvements

Planning-only document. No implementation has been done for this phase. The
existing `media_kit`/libmpv playback architecture and native-library safety
rules must be preserved. Phase 7/8 and Phase 9 work must remain untouched.

**Implementation sequence gate:** Phase 9 must be implemented completely,
including its automated verification, build check, and manual QA, before any
Phase 10 implementation begins.

## 1. Current Architecture Findings

### Player page and engine

- `lib/features/player/player_engine.dart` defines `PlayerEngine` and
  `MediaKitPlayerEngine` (media_kit 1.2.6 + `media_kit_video`). It exposes
  streams/getters for position, duration, playing, completed, buffering,
  error, tracks, and track, plus `open`, `play`, `pause`, `seek`, `setVolume`,
  `setMuted`, `setRate`, `setAudioTrack`, `setSubtitleTrack`, `dispose`, and
  `buildVideo`.
- **Native safety invariant (absolute):** `Player` creates its native
  `mpv_handle` asynchronously. `MediaKitPlayerEngine` never writes native
  properties before initialization (doing so previously crashed with
  `0xc0000005`). `open()` awaits native calls and sets `sub-auto`, volume,
  rate, mute, then opens the media. `setMuted`/`sub-auto` use
  `NativePlayer.setProperty` after initialization. Phase 10 engine work is
  **strictly additive and read-only** (exposing the existing volume stream and
  getter): it must not alter constructor/native initialization, property-write
  ordering, `open()`, disposal, or lifecycle ordering in any way.
- `PlayerEngineOwner` guarantees at most one native engine is alive. Its
  creation, ownership, and disposal behavior must be preserved exactly. Player
  route is `/player/:episodeId`, outside the shell (`AppShell`).
- `media_kit` 1.2.6 exposes `Player.stream.volume` (`Stream<double>`) and
  `Player.state.volume` (default `100.0`). The app's engine wrapper does not
  yet surface volume. Observing these is read-only and must never write back.
  Verified behavior in media_kit 1.2.6 source:
  - `Player.stream.volume` is backed by `PlatformPlayer.volumeController.stream`
    with `.distinct(previous == current)`, so consecutive identical volume
    events are already de-duplicated by media_kit.
  - `NativePlayer.setVolume(value)` (after awaiting native initialization and
    any video-controller initialization) only calls
    `_setPropertyDouble('volume', value)`; it does **not** directly update
    `Player.state.volume` or add to the volume controller.
  - `Player.state.volume` and `volumeStream` updates come asynchronously from
    the native libmpv `volume` property observer, which is registered during
    native initialization. `state.volume` is therefore **not** an immediate
    echo of a `setVolume` call and can lag. Initial default is `100.0`; a
    muted config can add `0.0`; `open()` does not reset volume.
  - Volume stream events carry **no request IDs, timestamps, or source**.
    Delayed events therefore cannot always be attributed to the request that
    produced them.

### Player state and behavior (`lib/features/player/player_page.dart`)

- `_PlayerPageState` owns the engine, settings snapshot, playback state
  (`_position`, `_duration`, `_playing`, `_completed`, `_buffering`,
  `_volume`, `_muted`, `_rate`, tracks, aspect), overlay visibility/timers,
  `_skipWatchedGuard`/`_skipTarget`, and progress/autosave logic.
- Volume state: `_volume` is updated optimistically in `_handleVolumeChanged`
  and `_adjustVolume` (scroll wheel and arrow shortcuts call `_adjustVolume`
  with ±5, clamped 0..100; unmutes when increasing while muted), then
  `_engine.setVolume` is called. There is currently no subscription to
  engine-reported volume, so `_volume` is app state only.
- `_skipForward()` adds `AppSettingsDefaults.skipOpeningSeconds` (currently
  **90** in `lib/data/services/app_settings.dart`) to `_position`, clamps to
  `_duration`, sets the watched-guard so the skip itself does not mark the
  episode watched, and seeks. Verified: the player skip button label
  (`'${AppSettingsDefaults.skipOpeningSeconds}s'` → `90s`) and tooltip
  (`'Skip opening (${AppSettingsDefaults.skipOpeningSeconds} seconds)'` →
  `90 seconds`) in `lib/features/player/widgets/player_controls_overlay.dart`
  already derive from the same constant; there are **no** hard-coded `85s`
  labels or tooltips in the player source. `player_logic_test.dart` asserts
  `skipOpeningSeconds == 90`, and `player_page_test.dart` expects 30s → 120s
  then button → 210s. The earlier plan's claim that the overlay hard-coded
  `85s` (inconsistent with the 90 constant) was inaccurate; the change is
  simply 90 → 85 at the constant plus test/derived-label updates.
- Keyboard input is implemented solely in `_handleKeyEvent(FocusNode,
  KeyEvent)` attached to the root `Focus(autofocus: true, onKeyEvent:
  _handleKeyEvent)` inside the player route `Scaffold` (no `FocusNode` field).
  It ignores `KeyUpEvent` and hardcodes:
  - `Space` or `K` → play/pause (KeyDown and KeyRepeat)
  - `ArrowLeft`/`ArrowRight` → seek −/+ `AppSettingsDefaults.seekStepSeconds`
    (10s, KeyDown and KeyRepeat)
  - `ArrowUp`/`ArrowDown` → volume +/−5 (KeyDown and KeyRepeat)
  - `M` → toggle mute (KeyDown and KeyRepeat)
  - `F` → fullscreen (KeyDown only)
  - `Escape` → exit fullscreen, else leave player; in failure state leaves
    (KeyDown only)
  - `N`/`P` → next/previous queue episode (KeyDown only)
  - `]`/`[` → step playback rate up/down (KeyDown and KeyRepeat)
  - `S` → skip forward 90s (KeyDown only)
  - `_showControls()` is currently called **before** key matching, so even
    unknown/ignored and consumed events show controls. Unknown keys return
    `ignored`; non-repeating keys receiving KeyRepeat currently return
    `handled` without re-executing.
- There is no dedicated focus node (implicit primary focus via
  `Focus(autofocus: true)`), no shortcut configuration model, no shortcut
  legend, and no keyboard feedback overlay. `_PlayerPageState` has a
  `_disposed` flag; `dispose()` cancels timers/subscriptions and releases the
  engine but currently has no focus node to dispose.
- Build stack: root `Focus` → `MouseRegion` → `Listener` → `Stack` with the
  video surface, error panel, loading/buffering indicators,
  `PlayerControlsOverlay` (when ready), resume notice, and autoplay countdown.
  `PlayerControlsOverlay` auto-hides via `IgnorePointer` +
  `AnimatedOpacity`; top bar currently has Back button, title, subtitle, and
  no shortcut button. Overlay button keys are `player-*` as listed in
  `player_page_test.dart`.
- Subtitle text uses `episodeBadgeLabel` from `episode_list_controller.dart`
  (Phase 9 changes badge labels from `E02` to `02`; only the Phase 9 test
  expectation changes).
- `lib/features/player/player_logic.dart` holds pure helpers (seek step
  constants, rate stepping, formatting, aspect modes, track labels); it is the
  right home for pure feedback/shortcut helpers if not split into new files.
- `lib/features/player/player_window_service.dart` abstracts fullscreen and
  window-close handling for tests.

### Settings, More page, and routing

- `SettingsRepository` stores string values in the existing `setting` table;
  `SettingKeys` has player volume/muted keys but no shortcut configuration.
  New keys need no schema migration.
- `AppSettings` (`lib/data/services/app_settings.dart`) is the typed snapshot
  of settings; `AppSettingsDefaults.skipOpeningSeconds = 90` is the single skip
  duration source for the skip seek, overlay label, and overlay tooltip.
  Changing it to 85 updates those paths; `player_logic_test.dart` and
  `player_page_test.dart` expectations must be updated accordingly.
- `AppBootstrap` loads initial settings before the shell renders; the player
  currently reads `appSettingsProvider.future` in `_initialize`. Shortcut
  configuration should be available immediately at player startup.
- `MorePage` lists Categories, Statistics, Backup & restore, Settings, About;
  routes are children of `/more` in `lib/core/router/app_router.dart`
  (`AppRoutes.more*`).
- Tests use `FakePlayerEngine` (`test/helpers/fake_player_engine.dart`), which
  records calls and emits events through broadcast controllers; adding volume
  to `PlayerEngine` requires extending the fake. `player_page_test.dart`
  contains keyboard tests with expectations tied to the current 90s skip and
  hardcoded defaults; its `_sendKey` helper sends KeyDown+KeyUp via
  `tester.sendKeyEvent` (no KeyRepeat helper exists yet).

### Flutter keyboard/route behavior (verified in the bundled Flutter SDK)

- `WidgetsApp` installs default shortcuts mapping `Escape` to `DismissIntent`
  through `SingleActivator(LogicalKeyboardKey.escape)`. `SingleActivator`'s
  `includeRepeats` defaults to `true`, so `DismissIntent` can be produced by
  Escape KeyDown or KeyRepeat.
- Flutter's `_DismissModalAction` is enabled only when the enclosing modal
  route has `barrierDismissible == true`; when invoked it calls
  `Navigator.of(context).maybePop()`.
- A descendant `Focus(onKeyEvent: ...)` runs before ancestor `Shortcuts`.
  Returning `KeyEventResult.handled` for Escape KeyDown/KeyRepeat therefore
  prevents `DismissIntent`/`maybePop`; ignoring KeyUp is safe because
  `DismissIntent` is only produced for KeyDown/KeyRepeat.
- Implication: the capture dialog must explicitly intercept Escape (KeyDown
  and KeyRepeat) in its own focused descendant handler and return `handled`
  so it can treat Escape as a candidate key without normal dialog dismissal;
  Cancel and barrier dismissal remain pointer/button paths. The legend dialog
  does not intercept Escape and uses normal dialog dismissal.

## 2. Confirmed Scope and Exclusions

### In scope

1. A keyboard shortcut legend button inside the player that opens a clear,
   scrollable reference of every player action and the user's current key
   assignments, updating immediately when configuration changes, without
   interrupting or permanently obscuring playback.
2. A Player Options page under More for assigning keys to player actions,
   preserving every existing shortcut as the initial default, restoring
   defaults, detecting/preventing conflicts, handling unsupported/invalid keys
   clearly, persisting across restarts, and sharing one configuration source
   with player keyboard handling and the legend.
3. Replacing the hardcoded 90-second skip with a fixed 85-second skip, keeping
   no separate 90-second action, and making the 85-second action's shortcut
   configurable (duration fixed).
4. Temporary on-player seek and volume feedback for arrow/seek/volume keys:
   accumulated signed seek amount (`+50s` for five +10s presses), actual
   resulting volume percentage (0–100), inactivity timer reset only by
   genuinely handled player actions (consumed/ignored events and KeyUp do not
   reset it), and fade-out about one second after input stops.

### Exclusions

- No changes to `MediaKitPlayerEngine` native initialization, native
  property-write ordering, disposal/lifecycle, or `PlayerEngineOwner`
  ownership rules (absolute preservation); no new native libraries, packages,
  or media_kit upgrades. Volume observation is strictly read-only: both the
  engine adapter and its consumers only read the existing volume stream/
  getter and never trigger `setVolume`, `setMuted`,
  `NativePlayer.setProperty`, or any write-back loop from observed events.
- No Phase 10 implementation starts until Phase 9 is complete and verified.
- No configurable seek step, volume step, skip duration, speed steps, or other
  numeric playback values.
- No mouse/gesture shortcut rebinding, no multi-key modifier combinations, no
  global hotkeys outside the player route.
- No changes to subtitles, tracks, aspect modes, progress autosave/watch
  marking, autoplay, or resume behavior.
- No redesign of the More page or existing Settings sections; Player Options
  is a new page.
- No non-Windows platform work.

## 3. Proposed Architecture and State Ownership

### 3.1 Shortcut model (`lib/features/player/player_shortcuts.dart`, pure)

- **Actions:** `enum PlayerShortcutAction` with label, short description, and
  repeat behavior:
  | Action | Default key(s) | Repeats while held |
  | --- | --- | --- |
  | `playPause` | `Space` (primary), `K` (alternate) | Yes (preserve current) |
  | `seekBackward` | `ArrowLeft` | Yes |
  | `seekForward` | `ArrowRight` | Yes |
  | `volumeUp` | `ArrowUp` | Yes |
  | `volumeDown` | `ArrowDown` | Yes |
  | `toggleMute` | `M` | Yes |
  | `toggleFullscreen` | `F` | No (KeyDown only) |
  | `exitOrBack` | `Escape` | No (KeyDown only) |
  | `previousEpisode` | `P` | No (KeyDown only) |
  | `nextEpisode` | `N` | No (KeyDown only) |
  | `speedDown` | `[` | Yes |
  | `speedUp` | `]` | Yes |
  | `skipForward` | `S` | No (KeyDown only) |
  Labels: "Skip forward 85 seconds" derived from
  `AppSettingsDefaults.skipOpeningSeconds`; "Seek backward 10 seconds"/"Seek
  forward 10 seconds" derived from `AppSettingsDefaults.seekStepSeconds`;
  "Volume up"/"Volume down"; "Mute/unmute"; "Toggle fullscreen"; "Exit
  fullscreen / leave player"; etc.
- **Binding representation:** immutable `PlayerShortcuts` holding
  `Map<PlayerShortcutAction, List<LogicalKeyboardKey>>`. Invariant: every
  action has exactly one required primary key; `playPause` additionally has an
  optional alternate key (default `K`). Each key appears at most once across
  all actions. Equality/hashCode are value-based (for provider equality/tests).
  Construction/validation rejects any invalid instance (missing action,
  unsupported key, duplicate/conflicting key, alternate on an action that does
  not allow one), so an invalid configuration cannot exist as a persistable
  model value. The same full validation is the single gate used by parsing,
  assignment, clear-alternate, restore-defaults, and repository writes.
- **Curated key registry:** explicit map of supported logical keys to stable
  serialized ids and display labels. Include letters A–Z, digits 0–9, `Space`,
  four arrow keys, `[`/`]`, `,`/`.`/`/`/`;`/`'`, `-`/`=`, `\`, `Page Up`,
  `Page Down`, `Home`, `End`, `Insert`, `Delete`, `Tab`, `Enter` (optional
  registry set kept readable). Each entry: `id` (e.g., `key_k`, `space`,
  `arrow_left`, `bracket_left`), `key` (`LogicalKeyboardKey`), `label`
  (`Space`, `K`, `Left`, `Right`, `Up`, `Down`, `[`, `]`, etc.).
  Unregistered logical keys (modifiers, F-keys/media keys unless intentionally
  registered, IME/unknown keys) are unsupported.
- **Conflict rules:** assigning a key already bound to any action/alternate
  (including the other slot of `playPause`) fails with a typed result naming
  the conflicting action (or "already assigned to this action's other key").
  No automatic swapping; the existing binding remains unchanged until a free
  key is chosen.
- **Serialization:** JSON string stored under one setting key:
  `{"version":1,"bindings":{"playPause":["space","key_k"],
  "seekBackward":["arrow_left"], ...}}` using registry ids.
  - Missing value → defaults.
  - Malformed JSON, unsupported version, unknown action id, unknown key id,
    missing required action, duplicate/conflicting keys, or alternate on an
    action that does not allow one → discard stored value and use full
    defaults (never throw at startup). `parsePlayerShortcuts` is a pure
    function with tests.
- **Pure helpers:** `PlayerShortcuts.defaults()`, `actionForKey(key)`,
  `keysFor(action)`, `keyLabel(key)`, `toJsonString()`, `parse(...)`, and
  `validateAssignment(current, action, key, {alternate})` returning either a
  valid next `PlayerShortcuts` or a failure (unsupported, conflict,
  duplicate-slot). `restoreDefaults()` returns `defaults()`.
- **Capture rules:** single keys only. During Player Options capture,
  modifiers held with a key (Ctrl/Alt/Meta/Shift) are rejected with a clear
  message; modifier-only key presses are rejected as unsupported. `Escape`
  is a supported key and can be captured (default for `exitOrBack`); while
  the capture dialog is open it treats `Escape` as a candidate key rather than
  canceling, and cancellation is via the Cancel button or barrier/close
  action. `Backspace` is not assigned; an explicit "Clear alternate" control
  removes `playPause`'s alternate.

### 3.2 Shortcut configuration state and persistence

- New setting key: `SettingKeys.playerShortcuts = 'player_shortcuts'`.
  Repository methods `getPlayerShortcuts()` (parse with default fallback) and
  `setPlayerShortcuts(PlayerShortcuts)` (serialize JSON). No schema migration.
- `AppBootstrap` loads `initialPlayerShortcuts` so the first player session
  uses persisted assignments without flicker.
- New `PlayerShortcutsController extends Notifier<PlayerShortcuts>` in
  `lib/features/player/player_shortcuts_controller.dart`:
  - `build()` returns `bootstrap.initialPlayerShortcuts` (defaults if
    unavailable).
  - `Future<void> assign(PlayerShortcutAction action, LogicalKeyboardKey key,
    {bool alternate = false})` validates via `validateAssignment`; on failure
    throws a typed `PlayerShortcutAssignmentException` with a user-facing
    message and does not mutate state or enqueue a write.
  - `Future<void> clearAlternate(PlayerShortcutAction action)` (for Play/Pause
    alternate).
  - `Future<void> restoreDefaults()` restores `PlayerShortcuts.defaults()`.
  - **Validation before persistence (safeguard):** every mutating method
    (`assign`, `clearAlternate`, `restoreDefaults`) must build a complete next
    `PlayerShortcuts` and pass full validation **before** updating provider
    state and **before** enqueueing a repository write. Full validation checks:
    all 13 actions have exactly one registry-supported primary key; alternate
    is absent except where allowed (`playPause`); no key appears in more than
    one slot/action; and the model round-trips unchanged through
    `toJsonString()`/`parsePlayerShortcuts()` with the current schema version.
    If validation fails, throw the typed assignment exception, keep provider
    state unchanged, and make zero repository calls. Never persist an invalid
    or partially built configuration.
    `SettingsRepository.setPlayerShortcuts` validates the model and serialized
    payload again and throws without writing if invalid. `getPlayerShortcuts`
    validates on load and returns full defaults for any invalid stored value.
  - **Serialized writes + generation guard (race safeguard):** a plain
    optimistic update/revert is unsafe because SQLite writes can complete or
    fail out of order relative to rapid user changes. All three mutating
    methods go through one mutation pipeline:
    - Inputs are validated and applied to a pending **desired** snapshot
      synchronously in call order, so provider state (and therefore player
      dispatch, legend, and Player Options UI) immediately reflects the latest
      intent.
    - Each accepted mutation increments a monotonic `_generation` and enqueues
      a write of that exact immutable snapshot onto a single serialized chain
      (`_writeQueue = _writeQueue.then(...)`) so repository writes execute
      strictly one at a time in call order; a newer mutation never starts its
      repository write before the older one settles. The queue is scoped to
      this controller and key only and does not touch unrelated settings.
    - The controller also tracks a **confirmed** snapshot (last successfully
      persisted value). On a write success, update confirmed only if that
      write's generation is newer than the generation of the currently
      confirmed snapshot; a stale success never regresses confirmed state.
    - On a write failure, revert provider state to the latest confirmed
      snapshot **only if the failing write's generation is still the latest
      accepted generation**. An older failed write therefore never reverts a
      newer successful configuration and never overwrites newer persisted
      state; its future still completes with an error so the originating UI
      action can report it. If the latest generation fails, provider state
      reverts to the last confirmed snapshot and the error propagates to the
      caller (SnackBar/inline error).
    - `assign`, `clearAlternate`, and `restoreDefaults` all use this same
      validated queue/generation path; `restoreDefaults` is not a special
      unqueued write.
    - Rapid sequences (e.g., assign A → assign B → restore defaults) end with
      provider state, confirmed snapshot, and persisted row equal to the last
      accepted intent when all writes succeed; if an older write fails and a
      later write succeeds, the later configuration stands; if the latest
      write fails, state reverts to the last confirmed snapshot (never to an
      older unconfirmed one). Unrelated preferences (theme, palettes, fonts,
      player volume/muted, etc.) are never read or written by this controller.
  - Provider `playerShortcutsProvider` is the single source of truth for
    `PlayerPage` key dispatch, the in-player legend, and Player Options.

### 3.3 Player keyboard dispatch and focus

- Add a dedicated `FocusNode _playerFocusNode` created in `_PlayerPageState`,
  attached to the existing root `Focus` (`focusNode: _playerFocusNode,
  autofocus: true`), and disposed in `PlayerPage.dispose()` exactly once with
  the other cleanup. Request focus only through a helper that checks
  `mounted`, the existing `_disposed` flag, and node usability inside a
  `WidgetsBinding.instance.addPostFrameCallback`; use it on initial build and
  after closing the legend dialog. Never call `requestFocus` after the widget
  is unmounted or the node is disposed (no post-dispose focus requests). No
  global `HardwareKeyboard` listener is added; events are handled only by the
  player route's focus subtree, preserving text fields, dialogs, menus, and
  shell pages.
- `_handleKeyEvent` becomes configuration-driven with explicit event-type
  semantics and a three-way outcome so *consuming* an event is distinct from
  *genuinely handling* an action:
  - `ignored` (`KeyEventResult.ignored`) — not our key/event; do nothing, do
    not show controls, do not touch the feedback timer.
  - `consumed` (`KeyEventResult.handled`, no action ran) — the event belongs
    to a bound shortcut but must not execute (KeyRepeat of a non-repeating
    action, or KeyRepeat of exit/leave in failure state); it is swallowed
    only to prevent downstream/default-handler fallback and does **not** call
    `_showControls()`, reset the feedback timer, or count as a handled action.
  - `handled` (`KeyEventResult.handled`, action executed) — the only outcome
    that calls `_showControls()` and restarts the feedback inactivity timer.
  Rules:
  1. **`KeyUpEvent`:** always ignored; it never executes an action, never
     calls `_showControls()`, never resets/extends the feedback timer, and
     never accumulates seek/volume feedback, for every key including
     configured ones.
  2. **Failure state:** only a `KeyDownEvent` matching the configured
     `exitOrBack` key leaves; `KeyRepeatEvent` for that key is consumed
     without leaving again, so repeated Escape cannot throw, navigate twice,
     or leave player state inconsistent; `KeyUpEvent` is always ignored per
     rule 1; all other keys ignored. (Back button remains.)
  3. Look up `action = ref.read(playerShortcutsProvider).actionForKey(key)`;
     if none, return `ignored` (unbound keys propagate normally and do not
     show controls or touch feedback). `_showControls()` is no longer called
     before matching; only a genuinely handled action shows controls.
  4. **`KeyDownEvent` (first press):** executes the action for every bound
     action: seek back/forward, volume up/down, play/pause, mute, speed
     down/up, and the non-repeating actions fullscreen, exitOrBack,
     previous/next, skip.
  5. **`KeyRepeatEvent` (key held):** executes only repeat-configured actions
     (play/pause, seek back/forward, volume up/down, mute, speed down/up), as
     today; non-repeating actions (fullscreen, exitOrBack, previous/next,
     skip) do not execute on repeat and return `consumed` (not `handled`), so
     they neither leak downstream nor show controls/reset feedback. Repeat
     seek/volume steps accumulate/update feedback and restart its timer.
  6. In fullscreen, `exitOrBack` exits fullscreen first; otherwise it leaves
     the player (existing behavior, unchanged).
  7. Only `handled` outcomes call `_showControls()` and reset the feedback
     inactivity timer if a feedback indicator is active; consumed and ignored
     events never do.
- **Focus lifecycle:** `_playerFocusNode` uses a `debugLabel`; the root
  `Focus` uses it with `autofocus: true`; `dispose()` cancels timers/
  subscriptions, disposes the node once, and guards any in-flight post-frame
  callback through the mounted/`_disposed` checks. After the legend closes
  (Close button, Escape, or barrier), schedule focus restoration through the
  same mounted-checked helper so player shortcuts resume and overlay buttons
  do not retain focus in a way that swallows keys; if the player route was
  disposed while the dialog closed, no focus request is made.
- **Dialog/popup isolation and Escape preservation:** `showDialog` pushes a
  route above the player, so the player `Focus` no longer receives keys while
  the legend or a capture dialog is open. In the legend dialog, `Escape`
  closes the dialog through the standard dialog route and does **not** leave
  the player; after closing, focus is restored to `_playerFocusNode` and
  player `Escape` resumes its normal exit-fullscreen/leave behavior. Overlay
  buttons remain clickable; clicking the shortcut button does not steal future
  key input because focus is explicitly restored.
- `PlayerPage` updates automatically when `playerShortcutsProvider` changes:
  key dispatch reads the provider live, the legend watches it, and Player
  Options writes it. Changing assignments while the player is open is not
  possible through UI, but provider updates (e.g., tests or future paths)
  reflect immediately in dispatch and legend.

### 3.4 Keyboard shortcut legend

- Add a dedicated icon button to `PlayerControlsOverlay`'s top bar (right side
  after the title): key `player-shortcuts-button`, icon
  `Icons.keyboard_alt_outlined`, tooltip "Keyboard shortcuts", callback
  `onShowShortcuts`. It follows existing overlay visibility/auto-hide
  behavior (accessible whenever controls are shown; tap/hover reveals
  controls) and does not add a persistent overlay to the video.
- New `PlayerShortcutsDialog` (`lib/features/player/widgets/player_shortcuts_dialog.dart`,
  `ConsumerWidget` watching `playerShortcutsProvider`):
  - `AlertDialog` with title "Keyboard shortcuts", key
    `player-shortcuts-dialog`, max width ~520px, max height constrained to a
    fraction of the window with `SingleChildScrollView` so all 13 actions fit
    on small windows.
  - One row per `PlayerShortcutAction` in a stable order matching Player
    Options, key `player-shortcut-row-<action.name>`: action label/description
    on the left; current key labels as non-editable chips/containers on the
    right (multiple chips for Play/Pause: Space and K, or current primary /
    alternate; if a key is cleared only remaining chips show). Because it
    watches the provider, customized assignments appear immediately.
  - Footer hint "Change shortcuts in More → Player Options" and a Close button
    key `player-shortcuts-close`. Escape, Close, and barrier tap close via the
    standard dialog route; Escape KeyDown/KeyRepeat dismissal never leaks to
    the player, and KeyUp is ignored. Dismissal restores focus to
    `_playerFocusNode` through the mounted-checked post-frame helper. Playback
    continues underneath; no player state changes while the dialog is open
    (Space/arrow keys are captured by the dialog, not the player).

### 3.5 Player Options page (More)

- Route: `AppRoutes.morePlayerOptions = '/more/player-options'`, child GoRoute
  path `'player-options'` under the `/more` branch, builder
  `PlayerOptionsPage`.
- `MorePage`: add a `ListTile` key `more-row-player-options` (leading
  `Icons.keyboard_outlined`, title "Player Options", subtitle "Keyboard
  shortcuts", chevron) placed in the first card after "Backup & restore" (or
  its own card before Settings — final placement chosen to keep existing rows
  and keys unchanged; planned: first card after Backup & restore). Navigation
  uses `context.push(AppRoutes.morePlayerOptions)`.
- New `lib/features/more/player_options_page.dart`:
  - `Scaffold` with AppBar "Player Options", centered content max width
    `AppLayout.maxFormWidth`, `ListView` with a short explanation and a
    `Card` listing all actions.
  - Each action row (`Key('player-option-<action.name>')`): title = action
    label, subtitle = description (e.g., "Fixed 85-second jump", "10-second
    step", "5% steps (0–100%)"), and key chips/buttons:
    - Primary key button key `player-option-primary-<action.name>` showing
      current key label; tapping opens the capture dialog for that slot.
    - For `playPause` alternate: second key button key
      `player-option-alternate-playPause` when assigned, plus a "Clear" action
      key `player-option-clear-alternate-playPause`. Other actions expose only
      the primary binding.
  - A "Restore Defaults" button key `player-options-restore-defaults` (e.g.,
    top-right of the actions card or below the list) calls
    `controller.restoreDefaults()`, showing a SnackBar "Player shortcuts
    restored to defaults." on success and an error SnackBar if persistence
    fails.
  - Persistence errors surface as SnackBars; assignment errors surface inline
    in the capture dialog without closing it.
- New `ShortcutCaptureDialog` (`lib/features/more/widgets/shortcut_capture_dialog.dart`):
  - Prompt: "Press a key for <Action label>" (with "Alternate key" for the
    alternate slot), current key, inline error area key
    `shortcut-capture-error`, Cancel button key `shortcut-capture-cancel`.
  - Own `Focus(autofocus: true, onKeyEvent: ...)` backed by a dedicated
    `FocusNode` owned/disposed by the dialog state's `dispose()`. Explicit
    event semantics with a three-way result (ignored/no-op, consumed, or
    handled as candidate evaluation):
    - `KeyDownEvent`: maps the logical key through the registry, rejects
      modifier combinations/modifier-only/unsupported keys with clear messages
      ("Key combinations are not supported. Press a single key." /
      "Unsupported key. Use a letter, number, arrow, or punctuation key."),
      and rejects conflicts ("K is already assigned to Play / pause.").
      Validation runs against the current provider configuration; the
      controller then runs the full validation-before-persistence pipeline
      before any repository write; on validation failure nothing is persisted
      and state is unchanged. On success calls `assign`/`clearAlternate`;
      closes on success (or stays open with a persistence error message if
      saving fails). Every `KeyDownEvent` the dialog evaluates (including
      `Escape` and unsupported keys) returns `KeyEventResult.handled` so the
      route consumes it rather than letting ancestors treat it as a shortcut.
    - `KeyRepeatEvent`: never assigns and never repeats error spam. For
      `Escape` (and every key) it returns `KeyEventResult.handled` so holding
      Escape cannot trigger the default dialog dismissal; for other keys it
      is consumed with no action so holding a key never repeatedly assigns.
    - `KeyUpEvent`: always ignored/no action and never assigns; releasing never
      triggers anything. Ignoring Escape KeyUp is safe because Flutter's
      `DismissIntent` is produced only for KeyDown/KeyRepeat.
  - **Escape capture mechanics (verified against the bundled Flutter SDK):**
    `WidgetsApp` maps Escape to `DismissIntent` via `SingleActivator` with
    `includeRepeats: true`; Flutter's `_DismissModalAction` is enabled only
    when the enclosing modal route has `barrierDismissible == true` and calls
    `Navigator.maybePop()`. A descendant `Focus.onKeyEvent` runs before
    ancestor `Shortcuts`, so the capture dialog's handler returning `handled`
    for Escape **KeyDown and KeyRepeat** prevents `DismissIntent`/`maybePop`
    entirely and lets Escape be evaluated as an ordinary candidate key: if
    `exitOrBack` owns Escape it shows the standard conflict message and stays
    open; if Escape is free it may be assigned. Repeated Escape (`KeyRepeat`)
    produces neither assignment nor dismissal; Escape KeyUp is ignored.
  - **Cancellation is explicit pointer paths only:** Cancel button
    (`shortcut-capture-cancel`), dialog close action, and barrier tap dismiss
    without changes; these do not rely on Escape. Since capture consumes every
    key event it processes, Escape never reaches the Player Options page
    underneath; there is no active player route while More/Player Options is
    shown and no global handler exists. Closing/canceling never leaves capture
    consuming keys elsewhere; text fields/dialogs on other pages are
    unaffected.

### 3.6 85-second skip

- Verified finding: `AppSettingsDefaults.skipOpeningSeconds` (currently `90`)
  is already the single source of truth. The overlay label (`${...}s` →
  `90s`) and tooltip (`Skip opening (${...} seconds)` → `90 seconds`) derive
  from it, and no hard-coded `85s` labels or tooltips exist in source; there
  are no stale `90` literals to hunt down beyond the constant and tests.
- Change `AppSettingsDefaults.skipOpeningSeconds` from `90` to `85`. This one
  constant stays the single source for the skip seek (`_skipForward`), skip
  button label (`85s`, key `player-skip-label`), tooltip (`Skip opening (85
  seconds)`), legend, Player Options, and tests; no separate 90s constant,
  action, or duration remains, and the duration is not configurable through
  settings or shortcuts. The shortcut key for `skipForward` is configurable
  through `PlayerShortcuts`.
- Update the existing test expectations that encode the old duration:
  `player_logic_test.dart` asserts `skipOpeningSeconds == 85`;
  `player_page_test.dart` changes from 30s → 120s → 210s to 30s → 115s →
  200s (skip key and button respectively). No other behavior changes.
- Preserve `_skipWatchedGuard`/`_skipTarget` logic and duration clamping.

### 3.7 Seek and volume feedback

- Pure feedback helpers in `lib/features/player/player_feedback.dart` (or
  `player_logic.dart`):
  - `enum PlayerFeedbackKind { seek, volume }`.
  - `PlayerFeedbackState { kind, seekSeconds, volumePercent }` and pure
    transition functions:
    - `onSeekStep(current, direction, stepSeconds)`: if current is an active
      seek indicator accumulate signed seconds (`+step`, `-step`); if starting
      fresh or switching from volume, start at `+step`/`-step`; clamp/format
      only for display (e.g., `+50s`, `-10s`, `0s`; seconds displayed as signed
      integer seconds, e.g., `+50s`).
    - `onVolumeResult(current, percent)`: switch to volume kind with
      `percent.clamp(0, 100).round()`; repeated presses replace the displayed
      value (no accumulation).
    - `onHide()`: clears active feedback and accumulation.
  - Formatters: `formatSeekFeedback(int seconds)` → `+50s`, `-10s`, `0s`;
    `formatVolumeFeedback(int percent)` → `75%`.
- `PlayerPage` state:
  - `_feedback` (`PlayerFeedbackState?`), `_feedbackVisible` bool, and
    `Timer? _feedbackTimer` (plus optional fade animation via
    `AnimatedOpacity`/`AnimatedSwitcher`).
  - On `seekBackward`/`seekForward` action: perform `_seekBy(±10s)` (default
    seek step), compute new feedback via `onSeekStep`, set visible true, and
    restart `_feedbackTimer` for `Duration(seconds: 1)`.
  - On `volumeUp`/`volumeDown`: call `_adjustVolume(±5)` (clamped 0..100, with
    existing unmute-on-increase behavior), then compute resulting
    `_volume.round().clamp(0, 100)` and set volume feedback; restart the 1s
    timer even when already at a bound (shows 0% or 100%). Mute key itself
    does not show volume feedback (only up/down per spec).
  - On any other genuinely handled player action (per the three-way dispatch
    outcome in 3.3; consumed repeats/ignored events/KeyUp do not qualify): if
    feedback is active, restart the inactivity timer without changing the
    displayed value; if feedback has already hidden, do nothing.
  - **Timer expiry and state reset (safeguard):** a single 1s timer is
    restarted only on genuinely handled actions. When it fires, set visible
    false (fade out ~200ms) and **fully clear the accumulated feedback state**
    (`_feedback = null`; seek accumulation and volume value discarded) at/
    after expiry, so the next seek after hiding starts fresh (e.g., `+10s`,
    never `+60s`) and the next volume press starts from a fresh indicator. A
    genuinely handled action pressed before expiry restarts the timer and
    keeps/updates the current accumulation; an ignored event or consumed
    non-executing repeat does nothing and does not extend the timer. Unbound
    keys return `ignored` and do not affect the timer. Cancel/reset the timer
    and feedback on episode change, leaving, failure, and `dispose()`.
  - Feedback is independent of `_controlsVisible` and playback state (except
    not shown in failure), rendered above the video with `IgnorePointer`.
- New presentational widget `PlayerFeedbackHud`
  (`lib/features/player/widgets/player_feedback_hud.dart`):
  - Placed in the player `Stack` after the controls overlay (and independent
    of auto-hide), e.g., bottom-center above the control bar
    (`Positioned(bottom: 110, left/right: 0, child: Center(...))`), compact
    rounded dark pill (`Color(0xDD1E1E1E)`) with a white icon + text:
    seek shows `fast_forward_rounded`/`fast_rewind_rounded` (or `swap`/arrow)
    and text key `player-seek-feedback` (e.g., `+50s`); volume shows speaker
    icon and text key `player-volume-feedback` (e.g., `75%`).
  - Animates opacity with ~150–200ms fade; hidden when not visible; does not
    block pointer events.
- Engine volume observation and bounded sync (strictly read-only):
  - Extend `PlayerEngine` with `Stream<double> get volumeStream;` and
    `double get volume;`. `MediaKitPlayerEngine` returns
    `_player.stream.volume` and `_player.state.volume` (strictly additive,
    read-only observation of existing media_kit properties; no new native
    calls, no property writes, and **no changes** to `open()`, constructor/
    native initialization ordering, disposal, or `PlayerEngineOwner`
    lifecycle). Observing these values must never write back: stream listeners
    only update UI state and never call `setVolume`, `setMuted`, engine/native
    setters, or any other write API. A volume stream event never triggers an
    additional `setVolume`.
  - **Why a bounded pending policy (verified media_kit 1.2.6 constraints):**
    `NativePlayer.setVolume` only issues `_setPropertyDouble('volume')`;
    `Player.stream.volume` events arrive asynchronously from the libmpv
    property observer and carry **no request IDs, timestamps, or source**;
    `volumeController.stream` is `.distinct(...)`; `state.volume` can lag and
    defaults to `100.0`; `open()` does not reset volume; a muted config can
    report `0.0`. Because events are untagged, no design can attribute an
    event to a specific request; an unbounded history of superseded targets is
    therefore insufficient (unbounded growth and still unable to distinguish a
    very late echo from an external change).
  - New pure `PlayerVolumeSync` (`lib/features/player/player_volume_sync.dart`)
    owns bounded reconciliation; `PlayerPage` feeds it write calls and stream
    events and applies its outcomes to `_volume`/slider/HUD:
    - **Bounded state (no history list):** `latestRequested` (double, 0..100,
      authoritative desired/pending target), `confirmed` (last accepted
      reported value), nullable `pendingTarget`, and a single protection window
      (`protecting` flag + one timer/serial). Constants: match tolerance `0.5`
      percentage points, protection window `W = 1s` (injectable timer/clock
      for deterministic fake-time tests). At most one pending target and one
      timer exist at any time.
    - **User/app volume write** (arrow keys via `_adjustVolume`, slider
      change, and the initial volume passed to `engine.open` on episode start):
      clamp target to 0..100. `PlayerPage` calls the sync only when it
      actually issues `engine.setVolume` (or passes the initial volume to
      `open`). If target equals the current `latestRequested` and existing
      early-return logic emits no write (e.g., `_adjustVolume` at a bound),
      create no pending target/window and call no `setVolume`; feedback still
      shows the current target. If a write is still issued for the same target
      (e.g., unmute while already at 100), it remains a single pending target
      (no extra write beyond that call). Otherwise set
      `latestRequested = target`, set `pendingTarget = target` directly
      (replacing any prior pending target; no history), start/restart the
      single protection window `W` with a new serial, and call
      `engine.setVolume(target)` exactly once. The latest requested value is
      authoritative and displayed immediately (clamped/rounded) while pending.
    - **Stream event** `reported` (clamped to 0..100; non-finite ignored):
      - Protection window active (covers the pending period and remains until
        `W` expires even after a matching echo):
        - If `pendingTarget != null` and `reported` matches
          `latestRequested` within tolerance: accept the confirmation echo
          (`confirmed = reported`, clear `pendingTarget`, update display/
          feedback to the reported value), and keep the protection window until
          its expiry so delayed older emissions are still rejected.
        - If it matches the already-confirmed latest value again or a repeated
          identical emission: idempotent no-op (media_kit `.distinct` may omit
          duplicate echoes anyway).
        - Otherwise (delayed superseded/intermediate value or an external /
          native change inside the window): ignore for display/state; the
          latest requested target stays displayed and authoritative.
      - Protection window expires with the latest target **never echoed**:
        clear `pendingTarget`/protection **without reverting** display or
        `latestRequested` (never regress to an older value or default `100`;
        `state.volume` is known to lag).
      - After protection expiry, any event is adopted as an external/native
        change: `confirmed = reported`, `latestRequested = reported`, update
        display/feedback clamped to 0..100, and do **not** call `setVolume`.
        This includes external changes after a pending request settles and a
        very late superseded emission arriving after `W` (documented
        untagged-event limitation).
      - Pure outcomes (`accepted` / `ignoredStale` / `externalAdopted` /
        `noOp`) let `PlayerPage` update UI deterministically without writing
        back.
    - **Repeated identical targets and rapid sequences:** A→B then delayed A
      while pending/window ignores A and keeps B; A→B then B emission accepts
      B; A→B where B never echoes expires the window while retaining B; a
      request identical to the current target does not write/pend again;
      repeated identical events are idempotent; A→B→C keeps only C pending
      (single timer/serial). If the latest target is never echoed and the
      actual native value differs, the requested value stays displayed until
      the window expires, after which the next reported event is adopted as
      external.
    - **Documented untagged-event limitations:** an external/native volume
      change that differs from the latest requested target during the
      protection window is suppressed until expiry (the next event after
      expiry is adopted); a superseded echo arriving after `W` is
      indistinguishable from an external change and is adopted; there is no
      exact request attribution; `engine.volume` getter is not used to confirm
      writes (can lag/default to `100.0`); the UI is not seeded from the
      getter — the existing settings/initial request remains the source, and
      the initial volume passed to `engine.open` is registered in the sync as
      the pending request when an episode opens (state-side only; no engine
      change), so startup echoes follow the same policy.
    - Cancel the volume subscription and protection timer in `dispose` (and
      reset pending/window on episode change/leaving) alongside
      `_subscriptions`. Volume feedback displays the clamped resulting target/
      confirmed percentage (0–100), never an unbounded value or stale
      regression; up/down at 100/0 still show `100%`/`0%`.
  - `FakePlayerEngine` gains a volume broadcast controller/field: `volumeStream`,
    `volume` getter, `setVolume` records the call and updates fake state (with
    an auto-echo switch, default on or off as tests require), and an explicit
    `emitVolume(double)` helper so tests can emit arbitrary stale/out-of-order/
    duplicate sequences deterministically; `dispose` closes the controller.
    Existing tests expecting `volumeCalls` remain valid.

### 3.8 State ownership summary

| State | Owner | Persistence / Source |
| --- | --- | --- |
| Shortcut assignments | `PlayerShortcutsController` (`playerShortcutsProvider`) | `player_shortcuts` JSON setting; bootstrap initial value; serialized write queue + generation guard |
| Active playback / position | `PlayerPage` (existing) | Engine streams + progress/autosave (existing) |
| Volume desired/displayed state | `PlayerPage` `_volume` + `PlayerVolumeSync` | Existing player volume/muted settings; bounded single pending target + 1s protection window |
| Observed engine volume (read-only) | `PlayerEngine.volumeStream` / `.volume` | media_kit `Player.stream.volume` / `state.volume`; never written back |
| Feedback indicator | `PlayerPage` local state + 1s timer + pure helpers; reset only by genuinely handled actions | Session-only |
| Skip duration | `AppSettingsDefaults.skipOpeningSeconds = 85` | Fixed constant (single source for seek, label, tooltip, legend, tests) |
| Legend contents | `PlayerShortcutsDialog` watching `playerShortcutsProvider` | Same provider as player dispatch |

## 4. File-by-File Implementation Breakdown

### New files

- `lib/features/player/player_shortcuts.dart` — `PlayerShortcutAction`,
  curated key registry, `PlayerShortcuts` immutable model, defaults, parsing/
  serialization, `actionForKey`, label/conflict validation,
  `PlayerShortcutAssignmentException` and failure types. Pure, no UI.
- `lib/features/player/player_shortcuts_controller.dart` —
  `PlayerShortcutsController` + `playerShortcutsProvider`; full validation
  before any state/persist write; serialized write queue with monotonic
  generation guard and confirmed snapshot; assign, clear alternate, restore
  defaults; stale failures cannot revert newer choices.
- `lib/features/player/player_feedback.dart` — feedback kind/state and pure
  transitions/formatters (`+50s`, `75%`).
- `lib/features/player/player_volume_sync.dart` — pure bounded volume sync
  (latest requested authoritative, single pending target, 1s protection
  window, tolerance 0.5, outcomes for stale/external/no-op; injectable timer).
- `lib/features/player/widgets/player_shortcuts_dialog.dart` — legend dialog
  watching the shortcuts provider; scrollable; keys
  `player-shortcuts-dialog`, `player-shortcut-row-<action>`,
  `player-shortcuts-close`.
- `lib/features/player/widgets/player_feedback_hud.dart` — transient overlay
  pill for seek/volume with fade, `IgnorePointer`, keys
  `player-seek-feedback`, `player-volume-feedback`.
- `lib/features/more/player_options_page.dart` — More → Player Options page
  listing all actions, current bindings, Restore Defaults.
- `lib/features/more/widgets/shortcut_capture_dialog.dart` — key capture
  dialog with dedicated `FocusNode`, unsupported/conflict/persistence error
  display; Escape candidate handling via descendant `Focus` returning
  `handled` for KeyDown/KeyRepeat to block `DismissIntent`; Cancel/barrier.

### Modified files

- `lib/data/services/app_settings.dart` — `skipOpeningSeconds` 90 → 85; no
  separate 90s constant remains.
- `lib/data/repositories/settings_repository.dart` — add
  `SettingKeys.playerShortcuts`; `getPlayerShortcuts()` (validate on read,
  full-default fallback) / `setPlayerShortcuts(...)` (validate model and
  serialized payload before writing; reject invalid without writing).
- `lib/core/bootstrap/app_bootstrap.dart` — load/expose
  `initialPlayerShortcuts`.
- `lib/core/router/app_router.dart` — add
  `AppRoutes.morePlayerOptions = '/more/player-options'` and child route
  `player-options` → `PlayerOptionsPage`.
- `lib/features/more/more_page.dart` — add `more-row-player-options` ListTile
  navigating to the new route; existing rows/keys unchanged.
- `lib/features/player/player_engine.dart` — add strictly read-only
  `volumeStream`/`volume` to `PlayerEngine`; implement in
  `MediaKitPlayerEngine` via `_player.stream.volume` / `_player.state.volume`
  (no changes to `open`, constructor/native initialization, property-write
  ordering, disposal, or `PlayerEngineOwner`).
- `lib/features/player/player_page.dart` — `_playerFocusNode` (post-frame
  mounted-checked focus requests, disposed once in `dispose()`); config-driven
  `_handleKeyEvent` using `playerShortcutsProvider` with
  ignored/consumed/handled outcomes; feedback state/timer/logic and HUD
  insertion; legend dialog opening/focus restoration; volume stream
  subscription feeding `PlayerVolumeSync` (bounded pending policy, no
  write-back); pass `onShowShortcuts` to controls overlay; preserve skip
  guard, progress/autosave, failure handling.
- `lib/features/player/widgets/player_controls_overlay.dart` — add
  `onShowShortcuts` callback and `player-shortcuts-button` in top bar; skip
  tooltip/label continue to derive from `skipOpeningSeconds` (now 85s);
  existing keys unchanged.
- `test/helpers/fake_player_engine.dart` — add volume stream/state/emitter as
  above.

### Test files (see section 6)

New `test/features/player/player_shortcuts_test.dart`,
`player_shortcuts_controller_test.dart`, `player_feedback_test.dart`,
`player_volume_sync_test.dart`, and
`test/features/more/player_options_page_test.dart`; updated
`player_page_test.dart`, `player_logic_test.dart` (skip constant/helpers),
`settings_repository_test.dart`, `more_page_test.dart`, and
`player_engine_owner_test.dart` (interface compilation/owner regression only;
no behavior changes).

## 5. Dependency and Asset Requirements

- **Packages:** none added. Uses existing `media_kit 1.2.6` /
  `media_kit_video` / `media_kit_libs_windows_video`, Flutter Material,
  Riverpod, go_router, and existing settings/bootstrap infrastructure.
- **Native Windows:** no new native libraries or property writes. Volume
  observation is strictly read-only and uses media_kit's existing `volume`
  stream/state (which observes the libmpv `volume` property); observing it
  must never call `setVolume`/`setMuted`/`NativePlayer.setProperty` or write
  back. Native player initialization ordering and `PlayerEngineOwner`
  creation/ownership/disposal behavior are preserved **absolutely**: no new
  `NativePlayer.setProperty` calls, no early writes before native
  initialization, and no reordering of engine creation, `open()`, or disposal
  (preserve protection against the `0xc0000005` init crash and the
  single-engine owner invariant).
- **Assets:** none. No font or image assets for this phase.
- **Persistence:** one new string setting key `player_shortcuts` (JSON
  versioned schema) in the existing `setting` table; no schema migration.
- **No pubspec.yaml changes required for Phase 10.**

## 6. Automated Test Plan

### Unit tests — shortcuts

- `player_shortcuts_test.dart`:
  - Defaults contain every current shortcut: Play/Pause `Space` + `K`,
    `ArrowLeft`/`ArrowRight` seek, `ArrowUp`/`ArrowDown` volume, `M` mute,
    `F` fullscreen, `Escape` exit/back, `P`/`N` previous/next, `[`/`]` speed,
    `S` skip forward 85s.
  - Every `PlayerShortcutAction` has a label/description and a default binding;
    action labels for skip/seek reference 85/10 seconds from defaults.
  - Registry maps every default key to a stable id/label and back; unknown
    logical key returns unsupported.
  - Serialization round-trips defaults and customized mappings; parsing `null`,
    malformed JSON, wrong version, unknown action, unknown key, conflicting
    duplicate keys, and alternate on unsupported action all return defaults.
  - `actionForKey` returns the right action for every configured key and null
    for unassigned keys.
  - `validateAssignment`: accepts free key, rejects key used by another action
    (naming the action), rejects duplicate within Play/Pause, rejects
    unsupported keys; state remains unchanged on failure.
  - **Full validation gate:** constructing/parsing a config missing an action,
    with duplicate/conflicting keys, unsupported keys, or an alternate on a
    non-`playPause` action fails/falls back; every valid mutation round-trips
    through JSON and re-parses to an equal model; `isValid`/validation covers
    the complete configuration, not only the changed binding.
  - `restoreDefaults` returns defaults; equality works.
- `player_feedback_test.dart`:
  - Five right-seek steps of 10s → `+50s`; left steps → negative; mixed
    accumulation e.g., `+10s` then `-10s` → `0s`; switching to volume clears
    seek accumulation; hide resets accumulation so a subsequent seek starts
    fresh (not continued).
  - Volume result clamps 0..100 and formats `0%`, `75%`, `100%`; repeated
    presses replace rather than accumulate. No unbounded values.
- `player_volume_sync_test.dart` (pure, fake-time, injectable timer):
  - Idle events are adopted as external changes clamped 0..100 without any
    write.
  - Write A sets `latestRequested`/pending A and requests one engine write;
    a matching echo within tolerance is accepted and confirmed; duplicate
    matching echo is idempotent.
  - **A→B then A emission:** during pending/protection window A is ignored
    (`ignoredStale`) and B remains authoritative/displayed; **A→B then B
    emission** accepts B; **A→B→C** keeps only C pending (single target/timer,
    no history growth).
  - Repeated identical request target does not create a new pending write or
    call `setVolume` again; feedback still shows the target.
  - Latest target never echoed: after protection window `W` expires with no
    match, pending/protection clear but `latestRequested`/displayed value
    never reverts to an older/default value; a subsequent external event is
    adopted.
  - External/native change after pending expiry is adopted (clamped) and never
    triggers a write; a late superseded emission after `W` is adopted as an
    external change (documented limitation asserted).
  - External/native change differing from latest requested during the
    protection window is ignored until expiry (documented suppression).
  - Non-finite/out-of-range emissions ignored or clamped; repeated identical
    stream events idempotent; protection timer resets only on a new write;
    dispose cancels timer/serial without callbacks.
  - Invariant: no sync transition ever requests a `setVolume` write in
    response to a stream event (outcome carries only display/state updates).
- `player_logic_test.dart` (extend): rate stepping/formatting unchanged;
  `AppSettingsDefaults.skipOpeningSeconds == 85`; shared feedback formatting
  assertions.

### Data / settings tests

- `settings_repository_test.dart` (extend): `getPlayerShortcuts` returns
  defaults when absent/malformed/conflicting/unsupported-version; **validate
  before persistence:** `setPlayerShortcuts` validates the model and
  serialized payload before writing, rejects invalid models without writing
  (stored value unchanged), and round-trips custom bindings; persistence
  errors surface as `PersistenceException`;
  `AppSettingsDefaults.skipOpeningSeconds == 85` (or dedicated settings test).
- `player_shortcuts_controller_test.dart`: `PlayerShortcutsController` builds
  from bootstrap; assign persists and updates state; assignment/persistence
  failure reverts and preserves previous bindings; clear alternate works;
  restore defaults persists defaults; **validation before persistence:**
  invalid/conflicting/unsupported assignments (and any candidate failing full
  config validation) throw, leave provider state unchanged, and make **zero**
  calls to a recording repository fake; only validated snapshots reach
  `setPlayerShortcuts`.
- `player_shortcuts_controller_test.dart` — persistence race tests (use a
  controllable repository fake with per-call completers/error injection):
  - Serialized writes: while write #1 is still pending, accepting mutation #2
    updates provider state immediately but does **not** issue repository
    write #2 until #1 completes; repository call order matches call order and
    final persisted value is the latest intent.
  - Older write fails, newer write succeeds: #1 fails after #2 was accepted;
    provider state is not reverted by the stale failure, #2 persists and is
    confirmed; #1's future still reports its error without undoing #2.
  - Newer latest write fails: after #1 succeeded (confirmed) and #2 fails,
    provider state reverts to confirmed #1 (never to an older unconfirmed
    snapshot) and #2's error propagates.
  - Out-of-order/stale completion defense: with a controllable fake, accept
    mutation #2 (incrementing generation) while write #1 is still pending,
    then settle #1 as success or failure and assert it cannot replace a newer
    confirmed snapshot or revert newer provider intent; additionally exercise
    the generation check through an exposed test seam that reports a stale
    success/failure for an older generation after a newer snapshot confirmed,
    asserting both are ignored.
  - Same queue/generation rules verified for `assign`, `clearAlternate`, and
    `restoreDefaults` (including rapid assign→assign→restore sequences and
    mixed success/failure).
  - Independence: writes touch only `player_shortcuts`; unrelated settings
    rows are never read or modified.

### Widget tests — player

- `player_page_test.dart` updates and additions:
  - Skip: `S` seeks current position + 85s (e.g., 30s → 115s), skip button
    label `85s`, tooltip mentions 85 seconds, button seek 115s → 200s; no
    test or UI path remains for 90 seconds.
  - All existing default shortcut tests still pass with unchanged keys:
    Space/K play/pause, Left/Right ±10s, Up/Down volume ±5, M mute + persist,
    `[`/`]` rate, F fullscreen, Escape exits fullscreen then leaves, N/P queue,
    failure-state Escape/back.
  - **KeyDown/KeyRepeat/KeyUp semantics:** explicit tests dispatching each
    event type (including injected `KeyRepeatEvent`s since `_sendKey` only
    sends down+up):
    - `KeyDownEvent` triggers every bound action once and shows controls.
    - `KeyRepeatEvent` triggers repeat-configured actions (play/pause, seek,
      volume, mute, speed) again and accumulates HUD/restarts timer (outcome
      `handled`). For non-repeating actions (fullscreen, exit/back/leave,
      previous/next, skip) it runs no action and returns `consumed`
      (`handled` result, not a handled action): it does **not** show controls,
      reset/extend the feedback timer, or change the HUD.
    - `KeyUpEvent` for any bound key returns `ignored`, executes no action,
      does not show controls, does not extend/reset the feedback timer, and
      does not alter seek/volume HUD.
    - Unknown/unbound keys return `ignored`: do not show controls, do not
      reset the feedback timer, do not leak as handled.
    - Controls visibility regression: an unknown key or consumed repeat does
      not make hidden controls appear; a genuinely handled action does.
  - **Escape preservation tests:** player `Escape` KeyDown in fullscreen exits
    fullscreen (not player), next KeyDown leaves player; in failure state
    Escape KeyDown leaves; repeated `KeyRepeatEvent` Escape in failure state
    is consumed without throwing, double-navigating, or corrupting state;
    `KeyUpEvent` never executes. The configured `exitOrBack` key follows the
    same rules.
  - Legend: `player-shortcuts-button` exists on ready overlay; tapping opens
    `player-shortcuts-dialog` listing every action and current key labels
    (`Space`/`K`, arrows, `S` with "85", etc.); Close button closes and focus
    returns to `_playerFocusNode` (subsequent key shortcut works); Escape
    closes dialog without leaving player (KeyUp ignored; repeated dismissal
    never reaches player); pressing Right/Space while legend is open does not
    seek/toggle playback; disposing the player while a dialog close completes
    does not throw or request focus after dispose.
  - Configured shortcuts: override provider/state with custom binding (e.g.,
    skip = G, playPause = Enter), verify new key works, old key no longer
    triggers action, legend reflects custom keys immediately, Restore
    Defaults in controller restores and dispatch/legend follow.
  - HUD seek: right arrow five times shows `+50s`; left arrow shows negative
    amount and accumulates; pressing another genuinely handled action resets
    the timer (still visible after key at 0.9s, hidden ~1s after the last
    key), while a consumed repeat of a non-repeating action (e.g., held skip/
    fullscreen) and KeyUp/unknown keys do not extend it; fade/disappear after
    ~1s; **after the indicator fully expires, accumulated feedback is reset**:
    pressing Right after expiry shows `+10s` (not `+60s`), and volume after
    expiry starts fresh; HUD visible even when controls auto-hide; controls
    visibility not permanently blocked.
  - HUD volume: up/down arrows show resulting percentage after each press
    (e.g., 100 → 95 → 90, clamping at 0/100: pressing up at 100 shows 100%,
    down at 0 shows 0%); repeated presses update value, no unbounded
    accumulation; mute/up unmute behavior preserved; fades after ~1s.
  - Volume stream integration (`PlayerVolumeSync` + `FakePlayerEngine`):
    `emitVolume` after the protection window updates slider/state as an
    external change; rapid key presses call `setVolume` with expected targets;
    A→B with delayed A emission keeps B displayed in HUD/slider; A→B with B
    emission accepts B; repeated identical requests add no extra writes;
    latest target never echoed keeps the requested value after window expiry
    (no regression to older/default 100); external change after expiry is
    adopted; HUD/slider show clamped values. Emitting any volume stream event
    (pending, stale, or external) causes **no** additional `setVolume` calls
    (`volumeCalls` count unchanged; read-only observation). Protection window
    behavior tested with fake time.
  - **Focus lifecycle:** `_playerFocusNode` is attached to the root `Focus`,
    receives keys after build, is reused after legend close (focus restoration
    works), and is disposed on player exit without errors; closing the legend
    and player simultaneously (dispose while dialog future resolves) causes no
    post-dispose focus request or exception (mounted/`_disposed` guard); keys
    still work after overlay button taps. Dispose/leave cancels feedback
    timer, volume protection timer, and subscriptions with no pending timer/
    subscription exceptions.
- `test/features/more/player_options_page_test.dart` (or under
  `test/features/player/`):
  - More → Player Options navigation via `more-row-player-options`; page lists
    all actions with default key labels.
  - Changing a key via capture dialog updates the page, persists in DB, and
    survives pumping a new app with the same database; player uses persisted
    key (integration with player test where practical).
  - Conflict attempt shows message naming the conflicting action, does not
    change binding or persist; unsupported key (modifier/media/unknown) shows
    clear message; modifier combo rejected. Validation happens before
    persistence: conflict/unsupported/invalid attempts make zero repository
    write calls and leave stored value unchanged.
  - Capture event semantics: `KeyDownEvent` evaluates/assigns; `KeyRepeatEvent`
    while holding any key never assigns, never repeats errors, and is consumed
    (returns handled) so it cannot fall through; `KeyUpEvent` never assigns
    and is ignored.
  - **Escape capture route-level tests:** with capture open for another action,
    Escape `KeyDown` reports a conflict with Exit/Back (assigned) or assigns
    if free, and the dialog stays open — the route/barrier must not pop
    (`DismissIntent`/`maybePop` blocked by the dialog's handled KeyDown).
    Escape `KeyRepeatEvent` does not assign, does not dismiss, does not leak;
    Escape `KeyUpEvent` is ignored and does not assign/dismiss. Cancel button
    (`shortcut-capture-cancel`) closes without changes; barrier tap dismissal
    still works (pointer path); dialog close action works. Clear/Restore
    allows default Escape restoration. Escape never leaks to the player/page
    underneath; other pages' text fields/dialogs remain unaffected.
  - Route-level tests pump the real dialog route (not just invoking the
    handler): `isDialogOpen` stays true after Escape KeyDown/KeyRepeat and
    becomes false after Cancel/barrier; unsupported/conflict evaluation still
    returns handled so no `DismissIntent` runs.
  - Play/Pause alternate: edit Space/K, clear alternate, defaults restore both.
  - Restore Defaults resets all rows and persists; SnackBar/message shown.
  - Repository failure (test override throwing) reverts UI and shows error;
    repository never receives invalid serialized data.
  - Capture dialog doesn't leak keys to other app pages; while legend is open
    no player actions fire.
- `more_page_test.dart` (extend): `more-row-player-options` exists and
  navigates; existing rows unchanged.
- Engine compile/fake tests: `player_engine_owner_test.dart` passes
  unchanged and verifies single-engine creation/ownership/disposal behavior
  (no ordering changes); fake volume stream/state behavior verified in player
  tests; engine read-only observation verified by asserting stream events
  never cause writes. No native engine integration test is added to unit
  tests; code review/diff must confirm `MediaKitPlayerEngine` changes are
  limited to exposing `_player.stream.volume`/`_player.state.volume` with no
  changes to constructor/init/`open`/write/dispose ordering.

### Regression checks

- Full `flutter test`, `flutter analyze`, and a Windows build (`flutter build
  windows`) pass, including all Phase 7/8 and Phase 9 tests (note Phase 9
  updates the player subtitle expectation from `E02` to `02`; Phase 10 updates
  skip expectations from 90 to 85).
- Existing player progress autosave, watched threshold, resume, autoplay,
  track selection, aspect, speed, and error-panel tests remain green.

## 7. Manual QA Checklist

### Shortcuts and legend

- Open a real episode in Windows release/debug build; click the keyboard
  shortcut button (visible with controls) → legend lists all actions and the
  current defaults including "Skip forward 85 seconds"; scrolls on smaller
  windows; Close/X/Escape closes it; playback continues; no permanent video
  obstruction.
- After customizing shortcuts in More → Player Options, reopen player legend:
  updated keys appear immediately; player responds to new keys and not old
  ones.
- Verify Space/K, Left/Right, Up/Down, M, F, Escape, P/N, `[`/`]`, `S` all
  match legend; fullscreen Escape exits fullscreen then next Escape leaves;
  holding non-repeating keys (S, F, N/P, Escape) does not repeat the action and
  does not show controls/reset the HUD timer, while holding arrows/volume/speed
  does; releasing keys never triggers actions or extends the HUD timer;
  unknown keys do not show controls or extend the HUD timer; after closing the
  legend with Close or Escape, player keys work immediately (focus restored).

### Player Options

- Navigate More → Player Options; every existing action is listed with its
  default. Assign a free key (letter, digit, arrow, punctuation) → works in
  player after restart.
- Attempt assigning a key already in use (including Play/Pause alternate) →
  clear conflict message, assignment unchanged.
- Press modifier-only/combo/unsupported/media key during capture → clear
  error, dialog stays usable; holding a key doesn't spam assignment, release
  does nothing. Escape capture behavior works (conflict message when
  Exit/Back owns Escape; dialog never closes on Escape KeyDown or held
  Escape KeyRepeat; KeyUp ignored; Cancel and barrier tap close without
  changes; reassign/restore works via Restore Defaults).
- Clear Play/Pause alternate; Restore Defaults restores Space/K and all other
  defaults; persist across restart; quickly change several keys or restore
  defaults after a slow save and confirm the final persisted/visible
  configuration always matches the last action; simulated save failure shows
  error and keeps prior confirmed binding.
- Changing shortcuts while player closed has no side effects on library/home
  keyboard behaviors, text fields, or dialogs.

### 85-second skip

- Skip button label shows `85s` and tooltip "Skip opening (85 seconds)";
  pressing `S` or button jumps 85 seconds (clamped at end) with existing
  watched-guard behavior; no 90-second UI or behavior remains; customizable
  skip key triggers the same fixed 85s jump.

### Seek/volume feedback

- With controls hidden, press Right five times at 10s → `+50s`; pressing Left
  reduces/accumulates signed amount; indicator fades ~1s after the last key.
- Press a different genuinely handled action while indicator visible → timer
  resets, still visible ~1s after last key; consumed repeats of non-repeating
  actions (held S/F/Escape), unknown keys, and KeyUp do not. After the
  indicator disappears (~1s), press Right again → shows `+10s`, proving
  accumulated feedback was reset after expiry.
- Up/Down arrows show resulting percentage 0–100; rapid presses update
  actual value, clamp at 100%/0%, no unbounded number; mute/up behavior
  preserved; fades ~1s after last key.
- Real libmpv volume matches displayed percentage and slider; rapid presses
  stay authoritative without jitter or regression to older values during the
  protection window; an external change after the window expires is reflected;
  audio behavior unchanged; observing engine volume never causes extra volume
  writes.
- HUD doesn't block clicks/controls or overlap badly in windowed/fullscreen;
  no orphan timers on leave/episode switch.

### Stability

- Play several episodes, skip, seek, change volume/tracks/aspect/rate, toggle
  fullscreen, exit player and app multiple times: no `0xc0000005` or native
  crash; no engine/alive-owner regressions; progress/resume/autoplay still
  work.
- Phase 7/8/9 features (season posters, Home/Library bulk operations, Escape
  selection fix, responsive selection bars, episode badges, palettes,
  bundled fonts and license page) still work; Phase 9 was completed and
  verified (tests, analyze, Windows build, manual QA) before Phase 10 started.

## 8. Risks and Mitigations

1. **Native libmpv stability regression** — Preserve native player
   initialization ordering and `PlayerEngineOwner` creation/ownership/
   disposal behavior absolutely; keep engine changes strictly additive and
   read-only (expose existing volume stream/getter only); no property writes
   from observation and no changes to constructor/init/`open()`/write/dispose
   ordering; manual QA with real playback and unchanged owner tests.
2. **Keyboard conflicts/focus lifecycle** — Handle keys only on the player
   route's `Focus` subtree with dedicated `_playerFocusNode`; dispose it
   exactly once in `PlayerPage.dispose()`; guard every post-frame focus
   request with mounted/`_disposed`; explicit KeyDown/KeyRepeat/KeyUp
   semantics with ignored/consumed/handled outcomes; ignore unbound keys;
   restore focus after legend close only while mounted; preserve player
   Escape handling (exit fullscreen/leave; repeated Escape in failure state
   consumed safely); test no post-dispose focus requests and no key leakage
   into playback or text fields.
3. **Shortcut data corruption/conflicts/persistence races** — Curated key
   registry; fully validate the complete configuration (all actions, registry
   keys, alternate rules, no duplicate keys, JSON round-trip) **before** state
   update and **before** any repository write; invalid models/payloads
   rejected without persistence; strict versioned JSON parsing with
   full-default fallback; serialized write queue + monotonic generation +
   confirmed snapshot so older writes (success or failure) cannot overwrite or
   revert newer intent; controller tests assert zero repository calls on
   invalid input and cover out-of-order completion/failure for assign,
   clearAlternate, and restoreDefaults.
4. **Space + K multi-binding** — Model primary + optional alternate for
   Play/Pause; conflict detection spans both slots; capture UI handles both
   and supports clearing alternate; Restore Defaults restores both.
5. **Escape role clash during key capture** — Verified Flutter default:
   Escape maps to `DismissIntent` (includeRepeats true); `_DismissModalAction`
   runs only for barrierDismissible routes and calls `maybePop`. Player
   Escape exits fullscreen/leaves (KeyDown only); legend uses standard dialog
   dismissal and restores player focus; capture dialog's descendant
   `Focus.onKeyEvent` returns `handled` for Escape KeyDown **and** KeyRepeat
   to block `DismissIntent`/`maybePop`, treating Escape only as a candidate
   key; KeyUp ignored; Cancel/barrier are explicit pointer dismissal paths.
   Route-level tests verify the dialog stays open on Escape KeyDown/KeyRepeat
   and closes via Cancel/barrier; no key leakage.
6. **Feedback timing/accumulation bugs** — Use pure state transitions and a
   single timer; reset timer only on genuinely handled actions (consumed
   non-executing repeats, ignored events, and KeyUp never reset/extend it);
   **fully reset accumulated feedback state after the indicator expires** so a
   later seek starts fresh; clear on hide/episode switch/dispose; test with
   fake timers at boundary times, after expiry, and controls hidden vs
   visible.
7. **Volume sync limitations/races** — Verified media_kit volume events are
   untagged (no request IDs; state may lag/default to 100) so exact
   attribution is impossible; use pure bounded `PlayerVolumeSync` (single
   pending target, latest requested authoritative, 1s protection window, 0.5
   tolerance, no history list): reject stale/older events during the window;
   on window expiry without echo retain the requested value; after expiry
   adopt later events as external read-only changes; document limitations
   (external change during window suppressed, late superseded echo after
   window adopted). Stream events never call `setVolume`; fake-time unit
   tests plus fake-engine integration; verify real libmpv.
8. **Skip single-source/test expectations** — Verified source has only
   `skipOpeningSeconds = 90` (label/tooltip derive from it; no hardcoded 85/90
   labels). Change the constant to 85, update `player_logic_test.dart` (==85)
   and `player_page_test.dart` expectations (30s → 115s → 200s), assert UI
   label/tooltip show 85; duration remains non-configurable.
9. **More page/route regressions** — Add the new row without changing
   existing keys/routes; add navigation tests; route lives under `/more` so
   shell state is preserved.
10. **Phase 9 overlap and sequence gate** — Phase 9 must be fully complete
    and verified (including its tests, analyze, build, manual QA) before
    Phase 10 starts; do not modify Phase 9 presentation logic here. The only
    prior overlap is the Phase 9 player subtitle badge expectation (`E02` →
    `02`), which Phase 10 inherits already updated.

## 9. Implementation Order

0. **Gate:** Confirm Phase 9 is complete and fully verified (full test suite,
   analyze, Windows build, Phase 9 manual QA). Only then begin Phase 10.
1. **Foundations:** `PlayerShortcuts` model, registry, defaults, full
   validation (including validation-before-persistence and JSON round-trip
   gate), serialization; `SettingsRepository` key/getter/setter with validation
   on read and before write; `AppBootstrap.initialPlayerShortcuts`;
   `PlayerShortcutsController`/provider with serialized write queue + monotonic
   generation + confirmed snapshot; unit/controller tests (invalid input never
   reaches repository; out-of-order completion/failure for assign,
   clearAlternate, restoreDefaults).
2. **Player engine volume observation:** strictly additive read-only
   `volumeStream`/`volume` on `PlayerEngine`/`MediaKitPlayerEngine`; extend
   `FakePlayerEngine` with volume controller/getter/`setVolume` auto-echo
   switch and explicit `emitVolume`; keep constructor/init/`open()`/write/
   dispose ordering and `PlayerEngineOwner` behavior absolutely unchanged; run
   owner tests.
3. **Pure volume sync + keyboard foundations:** implement/test pure
   `PlayerVolumeSync` with injectable timer (bounded pending policy, A→B
   stale/B echo, never-echo expiry retention, external adoption, no write-back)
   and pure feedback helpers; change `AppSettingsDefaults.skipOpeningSeconds`
   to 85 and update `player_logic_test.dart`/`player_page_test.dart` skip
   expectations.
4. **Player keyboard refactor + focus lifecycle:** dedicated
   `_playerFocusNode` attached to root `Focus`, disposed once in
   `PlayerPage.dispose()`, mounted/`_disposed`-checked post-frame focus helper;
   configuration-driven `_handleKeyEvent` with explicit KeyDown/KeyRepeat/KeyUp
   semantics and ignored/consumed/handled outcomes (no pre-match
   `_showControls`); failure-state repeated Escape consumed safely; 85s skip;
   preserve player Escape handling; update existing player tests; add
   customized-shortcut, event-semantics, consumed-vs-handled, repeat and
   Escape tests.
5. **Feedback HUD:** player timer/state with handled-only reset and full
   accumulation reset after expiry; integrate `PlayerVolumeSync` with
   `volumeStream` and the initial open request; `PlayerFeedbackHud`; tests
   (seek accumulation, reset after expiry, volume clamp, bounded stale/
   out-of-order sequences including A→B/A, A→B/B, never-echo expiry,
   external-after-expiry, no write-back, consumed repeat not extending timer,
   focus lifecycle, timer/fade, hidden controls, dispose).
6. **Legend:** overlay shortcut button; `PlayerShortcutsDialog`; Escape closes
   legend without leaving player; mounted-checked focus restoration to
   `_playerFocusNode`; legend tests (defaults, live updates, dialog isolation,
   focus restoration, dispose-during-close).
7. **Player Options:** route + More row; `PlayerOptionsPage`;
   `ShortcutCaptureDialog` with dedicated `FocusNode`, KeyDown evaluation,
   Escape KeyDown/KeyRepeat consumed to block `DismissIntent`/`maybePop`,
   KeyUp ignored; Cancel/barrier dismissal; validation-before-persistence;
   conflict/unsupported handling; Restore Defaults; route-level Escape tests
   and persistence/race error tests.
8. **Polish and verification:** key event/Escape/focus/read-only/stale-emission
   regression tests, more-page/keyboard isolation tests, full `flutter test`,
   `flutter analyze`, Windows build, and manual QA (real libmpv playback
   stability, timing/tuning of HUD fade, volume audio consistency, rapid
   shortcut-change persistence).

## 10. Acceptance Criteria

- A dedicated button inside the player opens a clear, scrollable keyboard
  shortcut legend listing every player action and the user's current
  assignments; it reflects customizations immediately, remains usable at
  small window sizes, closes without leaving the player (Escape/Close/barrier)
  and restores player focus, and does not permanently obscure playback.
- More contains a Player Options page where every existing shortcut is
  initially preserved; users can assign keys, see and prevent conflicts, get
  clear messages for invalid/unsupported keys, restore defaults, and have
  assignments persist across restarts. Player dispatch, legend, and Player
  Options use the same `PlayerShortcuts` provider. Shortcut writes are
  validated before persistence and serialized with a generation guard so
  rapid changes always leave the latest intent in state and storage, older
  failures cannot revert newer choices, and older writes cannot overwrite
  newer persisted configuration; out-of-order completion/failure is tested
  for `assign`, `clearAlternate`, and `restoreDefaults`, without coupling to
  unrelated preferences.
- The skip action is fixed at 85 seconds from one constant
  (`AppSettingsDefaults.skipOpeningSeconds = 85`) used by the seek, button
  label/tooltip, legend, Player Options, and tests; no 90-second action remains,
  the constant is not configurable, and its key is configurable.
- Seek feedback accumulates signed amounts (`+50s` for five +10s right presses,
  negative for left), resets its inactivity timer only on genuinely handled
  actions (KeyUp, ignored/unknown keys, and consumed non-executing repeats never
  reset it), fades about one second after input stops, and fully resets
  accumulated feedback after expiration. Volume feedback shows the actual
  clamped resulting percentage (0–100%) on repeated presses and fades about one
  second after input stops. Both stay visually clear without blocking video/
  controls. Volume state is reconciled with libmpv through strictly read-only
  observation using the bounded `PlayerVolumeSync` policy (single pending
  target, latest requested authoritative, 1s protection window, delayed older
  emissions suppressed, never-echo retains latest target, later external
  changes adopted after expiry; untagged-event limitations documented) with no
  duplicate state and no write-back from stream events.
- Shortcut configurations are fully validated (complete action coverage,
  registry-supported keys, alternate rules, no conflicts, JSON round-trip)
  before state update and before persistence; invalid input never reaches the
  repository or overwrites stored settings. KeyDown, KeyRepeat, and KeyUp
  semantics are explicitly tested with consumed vs genuinely handled outcomes:
  repeat-configured actions repeat, non-repeating actions execute once (repeat
  consumed without controls/HUD timer reset), and KeyUp never acts or resets
  HUD timers; unknown keys never show controls or affect feedback. The player
  has a dedicated focus node disposed in `dispose()`, never requests focus
  after disposal, and safely restores focus after legend close. Escape
  behavior is preserved and tested: player Escape exits fullscreen then leaves
  (KeyDown only; repeated Escape in failure state consumed safely); shortcut
  capture treats Escape KeyDown/KeyRepeat as a candidate key without dialog
  dismissal by blocking Flutter's default `DismissIntent`/`maybePop` (KeyUp
  ignored), with Cancel and barrier dismissal still working verified by
  route-level tests; legend Escape closes only the legend.
- Native player initialization ordering, property-write ordering, disposal
  ordering, and `PlayerEngineOwner` ownership/lifecycle behavior are preserved
  absolutely; engine changes are limited to read-only volume stream/getter.
  Existing native playback behavior, progress/autosave, autoplay/resume, and
  all Phase 7/8/9 features remain intact; existing tests (updated only for the
  85s skip and Phase 9 badge subtitle) and new tests pass; `flutter analyze` is
  clean; a Windows build succeeds; manual QA for playback is completed; no new
  packages, assets, schema migrations, or native libraries are introduced.
- Phase 9 was completed and fully verified (tests, analyze, Windows build,
  manual QA) before Phase 10 implementation began.
