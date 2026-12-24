import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart' show EpisodeGroupRecord, EpisodeRecord;
import '../../data/services/episode_models.dart';
import '../../data/services/natural_sort.dart';

/// Status filter of the episode list.
enum EpisodeFilter { all, unwatched, watched, inProgress }

String episodeFilterLabel(EpisodeFilter filter) {
  return switch (filter) {
    EpisodeFilter.all => 'All',
    EpisodeFilter.unwatched => 'Unwatched',
    EpisodeFilter.watched => 'Watched',
    EpisodeFilter.inProgress => 'In progress',
  };
}

/// What the main action button under the header counts should do.
enum EpisodePrimaryAction { continueWatching, start, watchAgain }

/// Resolved main action for the current episode list.
class EpisodePrimaryActionInfo {
  const EpisodePrimaryActionInfo({
    required this.action,
    required this.episode,
    required this.groupName,
    required this.episodeLabel,
  });

  final EpisodePrimaryAction action;
  final EpisodeRecord episode;
  final String groupName;
  final String episodeLabel;

  String get label {
    return switch (action) {
      EpisodePrimaryAction.continueWatching =>
        'Continue · $groupName · $episodeLabel',
      EpisodePrimaryAction.start => 'Start · $groupName · $episodeLabel',
      EpisodePrimaryAction.watchAgain => 'Watch again',
    };
  }
}

/// Formats an episode number without a trailing `.0`.
String formatEpisodeNumber(double number) {
  if (number == number.roundToDouble()) {
    return number.toStringAsFixed(0);
  }
  final text = number.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// Short badge such as `E01` or `E7.5`; `null` when no number was parsed.
String? episodeBadgeLabel(double? number) {
  if (number == null) {
    return null;
  }
  if (number == number.roundToDouble()) {
    return 'E${number.toStringAsFixed(0).padLeft(2, '0')}';
  }
  return 'E${formatEpisodeNumber(number)}';
}

/// Formats milliseconds as `mm:ss` or `h:mm:ss`.
String formatEpisodeDuration(int milliseconds) {
  final totalSeconds = (milliseconds / 1000).floor().clamp(0, 1 << 31);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${two(minutes)}:${two(seconds)}';
  }
  return '${two(minutes)}:${two(seconds)}';
}

/// Formats a byte count as `B`, `KB`, `MB`, or `GB`.
String formatFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024;
  if (kb < 1024) {
    return '${kb.toStringAsFixed(0)} KB';
  }
  final mb = kb / 1024;
  if (mb < 1024) {
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}

/// Pure state of the episode section: group chip, filter, sort and selection.
///
/// The controller only depends on the episode rows and groups pushed into
/// [updateData], so every rule from the extension plan can be unit tested
/// without a widget tree.
class EpisodeListController extends ChangeNotifier {
  List<EpisodeRecord> _episodes = const <EpisodeRecord>[];
  List<EpisodeGroupRecord> _groups = const <EpisodeGroupRecord>[];
  String? _selectedGroupKey;
  EpisodeFilter _filter = EpisodeFilter.all;
  bool _descending = false;
  bool _showExtras = false;
  bool _groupInitialized = false;
  int? _rangeAnchorId;
  final Set<int> _selectedIds = <int>{};

  List<EpisodeRecord> get episodes => _episodes;
  List<EpisodeGroupRecord> get groups => _groups;

  /// Selected group key, or `null` for the "All" chip.
  String? get selectedGroupKey => _selectedGroupKey;
  EpisodeFilter get filter => _filter;
  bool get descending => _descending;

  /// Whether extra files (openings, trailers, ...) appear in the list.
  bool get showExtras => _showExtras;
  int get selectedCount => _selectedIds.length;
  bool get selectionActive => _selectedIds.isNotEmpty;
  Set<int> get selectedIds => Set<int>.unmodifiable(_selectedIds);

  /// Non-missing, non-extra episodes used for counts and auto status.
  List<EpisodeRecord> get countedEpisodes => <EpisodeRecord>[
    for (final episode in _episodes)
      if (!episode.isMissing && !episode.isExtra) episode,
  ];

  EpisodeCounts get counts {
    var watched = 0;
    var total = 0;
    for (final episode in _episodes) {
      if (episode.isMissing || episode.isExtra) {
        continue;
      }
      total++;
      if (episode.isWatched) {
        watched++;
      }
    }
    return EpisodeCounts(watched: watched, total: total);
  }

  /// Total counted episodes inside [groupKey].
  EpisodeCounts countsForGroup(String groupKey) {
    var watched = 0;
    var total = 0;
    for (final episode in _episodes) {
      if (episode.groupKey != groupKey ||
          episode.isMissing ||
          episode.isExtra) {
        continue;
      }
      total++;
      if (episode.isWatched) {
        watched++;
      }
    }
    return EpisodeCounts(watched: watched, total: total);
  }

  /// Display name of the group, falling back to the folder name or "Main".
  String groupDisplayName(String groupKey) {
    for (final group in _groups) {
      if (group.groupKey == groupKey) {
        return episodeGroupDisplayName(group.groupKey, group.displayName);
      }
    }
    return episodeGroupDisplayName(groupKey, null);
  }

  /// Rows shown by the list for the current chip, filter, and sort.
  List<EpisodeRecord> get visibleEpisodes {
    final scoped = <EpisodeRecord>[];
    for (final episode in _episodes) {
      if (!_showExtras && episode.isExtra) {
        continue;
      }
      if (_selectedGroupKey != null && episode.groupKey != _selectedGroupKey) {
        continue;
      }
      if (!_matchesFilter(episode)) {
        continue;
      }
      scoped.add(episode);
    }
    if (_descending) {
      return scoped.reversed.toList(growable: false);
    }
    return scoped;
  }

  /// Visible rows that can be selected (missing files are excluded).
  List<int> get selectableVisibleIds => <int>[
    for (final episode in visibleEpisodes)
      if (!episode.isMissing) episode.id,
  ];

  bool isSelected(int episodeId) => _selectedIds.contains(episodeId);

  bool canSelect(int episodeId) {
    return selectableVisibleIds.contains(episodeId);
  }

  bool _matchesFilter(EpisodeRecord episode) {
    return switch (_filter) {
      EpisodeFilter.all => true,
      // Missing files only appear under the All filter, so counts and
      // Play / Watched filters describe real files.
      EpisodeFilter.unwatched => !episode.isMissing && !episode.isWatched,
      EpisodeFilter.watched => !episode.isMissing && episode.isWatched,
      EpisodeFilter.inProgress =>
        !episode.isMissing && !episode.isWatched && episode.positionMs > 0,
    };
  }

  /// Pushes fresh repository data into the controller.
  ///
  /// The default group chip is the group of the last played episode, or the
  /// first group when nothing has been played yet.
  void updateData({
    required List<EpisodeRecord> episodes,
    required List<EpisodeGroupRecord> groups,
  }) {
    if (identical(episodes, _episodes) && identical(groups, _groups)) {
      return;
    }
    _episodes = episodes;
    _groups = groups;

    if (!_groupInitialized) {
      // Wait for the first non-empty group list so the default chip can be
      // the last played episode's group (or the first group).
      if (_groups.isNotEmpty) {
        _groupInitialized = true;
        _selectedGroupKey = _defaultGroupKey();
      }
    } else if (_selectedGroupKey != null &&
        !_groups.any((group) => group.groupKey == _selectedGroupKey)) {
      _selectedGroupKey = _groups.isEmpty ? null : _groups.first.groupKey;
      _selectedIds.clear();
    }

    // Drop selections that are no longer selectable (for example when a
    // selected file becomes missing during a rescan).
    final selectable = selectableVisibleIds.toSet();
    _selectedIds.removeWhere((id) => !selectable.contains(id));
    if (_selectedIds.isEmpty) {
      _rangeAnchorId = null;
    }
    notifyListeners();
  }

  String? _defaultGroupKey() {
    if (_groups.isEmpty) {
      return null;
    }
    EpisodeRecord? latest;
    for (final episode in _episodes) {
      final playedAt = episode.lastPlayedAt;
      if (playedAt == null) {
        continue;
      }
      if (latest == null ||
          (latest.lastPlayedAt != null &&
              playedAt.isAfter(latest.lastPlayedAt!))) {
        latest = episode;
      }
    }
    if (latest != null &&
        _groups.any((group) => group.groupKey == latest!.groupKey)) {
      return latest.groupKey;
    }
    return _groups.first.groupKey;
  }

  /// Resolves the Continue / Start / Watch again action.
  EpisodePrimaryActionInfo? get primaryAction {
    final counted = countedEpisodes;
    if (counted.isEmpty) {
      return null;
    }

    EpisodeRecord? inProgress;
    for (final episode in counted) {
      if (episode.isWatched || episode.positionMs <= 0) {
        continue;
      }
      if (inProgress == null) {
        inProgress = episode;
        continue;
      }
      final currentAt = episode.lastPlayedAt;
      final previousAt = inProgress.lastPlayedAt;
      if (currentAt != null &&
          (previousAt == null || currentAt.isAfter(previousAt))) {
        inProgress = episode;
      }
    }
    if (inProgress != null) {
      return _actionInfo(EpisodePrimaryAction.continueWatching, inProgress);
    }

    for (final episode in counted) {
      if (!episode.isWatched) {
        return _actionInfo(EpisodePrimaryAction.start, episode);
      }
    }
    return _actionInfo(EpisodePrimaryAction.watchAgain, counted.first);
  }

  EpisodePrimaryActionInfo _actionInfo(
    EpisodePrimaryAction action,
    EpisodeRecord episode,
  ) {
    final number = episode.episodeNumber;
    final episodeLabel = number != null
        ? 'Episode ${formatEpisodeNumber(number)}'
        : episodeBaseName(episode.fileName);
    return EpisodePrimaryActionInfo(
      action: action,
      episode: episode,
      groupName: groupDisplayName(episode.groupKey),
      episodeLabel: episodeLabel,
    );
  }

  void setGroup(String? groupKey) {
    if (_selectedGroupKey == groupKey) {
      return;
    }
    _selectedGroupKey = groupKey;
    _clearSelectionInternal();
    notifyListeners();
  }

  void setFilter(EpisodeFilter filter) {
    if (_filter == filter) {
      return;
    }
    _filter = filter;
    _clearSelectionInternal();
    notifyListeners();
  }

  void toggleSort() {
    _descending = !_descending;
    notifyListeners();
  }

  /// Shows or hides extra files. Selected rows that become hidden are
  /// deselected so bulk actions never touch invisible rows.
  void setShowExtras(bool show) {
    if (_showExtras == show) {
      return;
    }
    _showExtras = show;
    final selectable = selectableVisibleIds.toSet();
    _selectedIds.removeWhere((id) => !selectable.contains(id));
    if (_selectedIds.isEmpty) {
      _rangeAnchorId = null;
    }
    notifyListeners();
  }

  /// Enters selection mode with [episodeId] as the only selected row.
  void startSelection(int episodeId) {
    if (!canSelect(episodeId)) {
      return;
    }
    _selectedIds
      ..clear()
      ..add(episodeId);
    _rangeAnchorId = episodeId;
    notifyListeners();
  }

  /// Toggles one row in selection mode. Deselecting the last row leaves
  /// selection mode.
  void toggleSelection(int episodeId) {
    if (!canSelect(episodeId)) {
      return;
    }
    if (_selectedIds.remove(episodeId)) {
      if (_selectedIds.isEmpty) {
        _rangeAnchorId = null;
      }
    } else {
      _selectedIds.add(episodeId);
      _rangeAnchorId ??= episodeId;
    }
    notifyListeners();
  }

  /// Adds every selectable visible row from the anchor through [episodeId].
  void selectRange(int episodeId) {
    final ids = selectableVisibleIds;
    final targetIndex = ids.indexOf(episodeId);
    if (targetIndex < 0) {
      return;
    }
    final anchor = _rangeAnchorId;
    final anchorIndex = anchor == null ? -1 : ids.indexOf(anchor);
    if (anchorIndex < 0) {
      startSelection(episodeId);
      return;
    }
    final start = anchorIndex < targetIndex ? anchorIndex : targetIndex;
    final end = anchorIndex < targetIndex ? targetIndex : anchorIndex;
    for (var i = start; i <= end; i++) {
      _selectedIds.add(ids[i]);
    }
    notifyListeners();
  }

  void selectAll() {
    _selectedIds
      ..clear()
      ..addAll(selectableVisibleIds);
    final ids = selectableVisibleIds;
    _rangeAnchorId = ids.isEmpty ? null : ids.first;
    notifyListeners();
  }

  void invertSelection() {
    final all = selectableVisibleIds.toSet();
    final inverted = all.difference(_selectedIds.toSet());
    _selectedIds
      ..clear()
      ..addAll(inverted);
    if (_selectedIds.isEmpty) {
      _rangeAnchorId = null;
    }
    notifyListeners();
  }

  void clearSelection() {
    if (_selectedIds.isEmpty) {
      return;
    }
    _clearSelectionInternal();
    notifyListeners();
  }

  void _clearSelectionInternal() {
    _selectedIds.clear();
    _rangeAnchorId = null;
  }
}

/// Creates one controller per anime detail page instance.
final episodeListControllerProvider = Provider.autoDispose
    .family<EpisodeListController, int>((ref, animeId) {
      final controller = EpisodeListController();
      ref.onDispose(controller.dispose);
      return controller;
    });
