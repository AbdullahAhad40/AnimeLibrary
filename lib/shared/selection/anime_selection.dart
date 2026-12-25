import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable bulk-selection state for a single page surface.
///
/// Selection is stored as explicit anime IDs. Callers always intersect these
/// IDs with the currently visible entries before displaying counts or running
/// bulk actions.
@immutable
class AnimeSelectionState {
  AnimeSelectionState({
    this.selectionMode = false,
    Set<int> selectedIds = const <int>{},
  }) : selectedIds = Set<int>.unmodifiable(selectedIds);

  static final AnimeSelectionState inactive = AnimeSelectionState();

  final bool selectionMode;
  final Set<int> selectedIds;

  bool get isEmpty => selectedIds.isEmpty;
  int get count => selectedIds.length;
}

/// Shared selection-mode controller used by independent provider instances.
class AnimeSelectionController extends Notifier<AnimeSelectionState> {
  @override
  AnimeSelectionState build() => AnimeSelectionState();

  /// Enters selection mode while keeping any existing selection.
  void enterSelection() {
    if (state.selectionMode) {
      return;
    }
    state = AnimeSelectionState(
      selectionMode: true,
      selectedIds: state.selectedIds,
    );
  }

  /// Enters selection mode with only [animeId] selected.
  void startSelectionWith(int animeId) {
    state = AnimeSelectionState(selectionMode: true, selectedIds: {animeId});
  }

  /// Toggles [animeId] while selection mode is active.
  void toggleSelected(int animeId) {
    if (!state.selectionMode) {
      return;
    }
    final ids = <int>{...state.selectedIds};
    if (!ids.remove(animeId)) {
      ids.add(animeId);
    }
    state = AnimeSelectionState(selectionMode: true, selectedIds: ids);
  }

  /// Replaces the selection with [visibleIds] and keeps selection mode active.
  void selectAll(Iterable<int> visibleIds) {
    state = AnimeSelectionState(
      selectionMode: true,
      selectedIds: visibleIds.toSet(),
    );
  }

  /// Clears selected IDs while keeping selection mode active.
  void clearSelection() {
    if (!state.selectionMode && state.selectedIds.isEmpty) {
      return;
    }
    state = AnimeSelectionState(selectionMode: state.selectionMode);
  }

  /// Exits selection mode and clears all selected IDs.
  void exitSelection() {
    if (!state.selectionMode && state.selectedIds.isEmpty) {
      return;
    }
    state = AnimeSelectionState();
  }

  /// Drops selected IDs that are no longer visible.
  ///
  /// Does nothing while inactive or when every selected ID remains visible.
  /// Selection mode stays active even when the visible set becomes empty.
  void retainVisible(Iterable<int> visibleIds) {
    if (!state.selectionMode) {
      return;
    }
    final visible = visibleIds.toSet();
    final retained = state.selectedIds.where(visible.contains).toSet();
    if (retained.length == state.selectedIds.length) {
      return;
    }
    state = AnimeSelectionState(selectionMode: true, selectedIds: retained);
  }
}

/// Selection state for Home collections (Default/Favourites and every custom
/// collection).
final homeSelectionProvider =
    NotifierProvider<AnimeSelectionController, AnimeSelectionState>(
      AnimeSelectionController.new,
    );

/// Selection state for the main Anime Library page.
final librarySelectionProvider =
    NotifierProvider<AnimeSelectionController, AnimeSelectionState>(
      AnimeSelectionController.new,
    );
