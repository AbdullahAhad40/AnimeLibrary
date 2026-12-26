import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/features/anime_detail/episode_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';

EpisodeRecord episode({
  required int id,
  int animeId = 1,
  String groupKey = '',
  String? fileName,
  double? number,
  int sortIndex = 0,
  bool isWatched = false,
  int positionMs = 0,
  int? durationMs,
  bool isMissing = false,
  bool isExtra = false,
  DateTime? lastPlayedAt,
}) {
  final name = fileName ?? 'episode$id.mp4';
  return EpisodeRecord(
    id: id,
    animeId: animeId,
    groupKey: groupKey,
    relPath: groupKey.isEmpty ? name : '$groupKey/$name',
    fileName: name,
    fileSize: 1024,
    episodeNumber: number,
    sortIndex: sortIndex,
    isExtra: isExtra,
    durationMs: durationMs,
    positionMs: positionMs,
    isWatched: isWatched,
    lastPlayedAt: lastPlayedAt,
    isMissing: isMissing,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

EpisodeGroupRecord group(String key, int sortOrder, {String? displayName}) {
  return EpisodeGroupRecord(
    animeId: 1,
    groupKey: key,
    displayName: displayName,
    sortOrder: sortOrder,
  );
}

void main() {
  late EpisodeListController controller;

  setUp(() {
    controller = EpisodeListController();
  });

  tearDown(() {
    controller.dispose();
  });

  test('formats numbers, badges, durations and file sizes', () {
    expect(formatEpisodeNumber(7), '7');
    expect(formatEpisodeNumber(7.5), '7.5');
    expect(episodeBadgeLabel(null), isNull);
    expect(episodeBadgeLabel(1), '01');
    expect(episodeBadgeLabel(2), '02');
    expect(episodeBadgeLabel(12), '12');
    expect(episodeBadgeLabel(13), '13');
    expect(episodeBadgeLabel(14), '14');
    expect(episodeBadgeLabel(100), '100');
    expect(episodeBadgeLabel(2.5), '2.5');
    expect(episodeBadgeLabel(7.25), '7.25');
    expect(episodeBadgeLabel(0), '00');
    expect(formatEpisodeDuration(0), '00:00');
    expect(formatEpisodeDuration(75000), '01:15');
    expect(formatEpisodeDuration(3661000), '1:01:01');
    expect(formatFileSize(512), '512 B');
    expect(formatFileSize(2048), '2 KB');
    expect(formatFileSize(5 * 1024 * 1024), '5.0 MB');
    expect(formatFileSize(2 * 1024 * 1024 * 1024), '2.00 GB');
  });

  test('default chip is the last played group, otherwise the first group', () {
    final episodes = [
      episode(id: 1, groupKey: '', number: 1),
      episode(id: 2, groupKey: 'Season 2', number: 1),
      episode(id: 3, groupKey: '', number: 2),
    ];
    final groups = [group('', 0), group('Season 2', 1)];

    controller.updateData(episodes: episodes, groups: const []);
    expect(controller.selectedGroupKey, isNull);

    controller.updateData(episodes: episodes, groups: groups);
    expect(controller.selectedGroupKey, '');

    final played = EpisodeListController();
    addTearDown(played.dispose);
    played.updateData(
      episodes: [
        episode(id: 1, groupKey: '', lastPlayedAt: DateTime.utc(2026, 1, 1)),
        episode(
          id: 2,
          groupKey: 'Season 2',
          lastPlayedAt: DateTime.utc(2026, 2, 1),
        ),
      ],
      groups: groups,
    );
    expect(played.selectedGroupKey, 'Season 2');
  });

  test('filters by group and status, and sort toggle reverses order', () {
    final episodes = [
      episode(id: 1, groupKey: 'A', number: 1, isWatched: true),
      episode(id: 2, groupKey: 'A', number: 2, positionMs: 5000),
      episode(id: 3, groupKey: 'A', number: 3),
      episode(id: 4, groupKey: 'A', number: 4, isMissing: true),
      episode(id: 5, groupKey: 'B', number: 1),
    ];
    controller.updateData(
      episodes: episodes,
      groups: [group('A', 0), group('B', 1)],
    );
    expect(controller.selectedGroupKey, 'A');
    expect(controller.visibleEpisodes.map((row) => row.id), [1, 2, 3, 4]);

    controller.toggleSort();
    expect(controller.visibleEpisodes.map((row) => row.id), [4, 3, 2, 1]);

    controller.setFilter(EpisodeFilter.watched);
    expect(controller.visibleEpisodes.map((row) => row.id), [1]);

    controller.setFilter(EpisodeFilter.inProgress);
    expect(controller.visibleEpisodes.map((row) => row.id), [2]);

    controller.setFilter(EpisodeFilter.unwatched);
    // Unwatched includes in-progress rows; missing rows only appear under All.
    expect(controller.visibleEpisodes.map((row) => row.id), [3, 2]);

    controller.setFilter(EpisodeFilter.all);
    controller.setGroup(null);
    expect(controller.visibleEpisodes.map((row) => row.id), [5, 4, 3, 2, 1]);
  });

  test('counts ignore missing and extra episodes, per anime and per group', () {
    controller.updateData(
      episodes: [
        episode(id: 1, groupKey: 'A', number: 1, isWatched: true),
        episode(id: 2, groupKey: 'A', number: 2),
        episode(id: 3, groupKey: 'B', number: 1, isWatched: true),
        episode(id: 4, groupKey: 'B', number: 2, isMissing: true),
        episode(
          id: 5,
          groupKey: 'B',
          number: 99,
          isExtra: true,
          isWatched: true,
        ),
      ],
      groups: [group('A', 0), group('B', 1)],
    );
    expect(controller.counts.watched, 2);
    expect(controller.counts.total, 3);
    expect(controller.countsForGroup('A').watched, 1);
    expect(controller.countsForGroup('A').total, 2);
    expect(controller.countsForGroup('B').watched, 1);
    expect(controller.countsForGroup('B').total, 1);
    expect(controller.countsForGroup('A').hasEpisodes, isTrue);
  });

  test('primary action follows continue, start, and watch again rules', () {
    expect(controller.primaryAction, isNull);

    controller.updateData(
      episodes: [
        episode(id: 1, number: 1, isWatched: true),
        episode(
          id: 2,
          number: 2,
          positionMs: 40000,
          lastPlayedAt: DateTime.utc(2026, 2, 1),
        ),
        episode(
          id: 3,
          number: 3,
          positionMs: 10000,
          lastPlayedAt: DateTime.utc(2026, 2, 2),
        ),
        episode(id: 4, number: 4),
      ],
      groups: [group('', 0)],
    );
    var action = controller.primaryAction!;
    expect(action.action, EpisodePrimaryAction.continueWatching);
    expect(action.episode.id, 3);
    expect(action.label, 'Continue · Main · Episode 3');

    final fresh = EpisodeListController();
    addTearDown(fresh.dispose);
    fresh.updateData(
      episodes: [
        episode(id: 1, number: 1, isWatched: true),
        episode(id: 2, number: 2),
        episode(id: 3, number: 3),
      ],
      groups: [group('', 0)],
    );
    action = fresh.primaryAction!;
    expect(action.action, EpisodePrimaryAction.start);
    expect(action.episode.id, 2);
    expect(action.label, 'Start · Main · Episode 2');

    final done = EpisodeListController();
    addTearDown(done.dispose);
    done.updateData(
      episodes: [
        episode(id: 1, number: 1, isWatched: true),
        episode(id: 2, number: 2, isWatched: true),
      ],
      groups: [group('', 0)],
    );
    action = done.primaryAction!;
    expect(action.action, EpisodePrimaryAction.watchAgain);
    expect(action.episode.id, 1);
    expect(action.label, 'Watch again');
  });

  test(
    'selection rules cover toggle, select all, invert, range, and scope',
    () {
      controller.updateData(
        episodes: [
          episode(id: 1, number: 1),
          episode(id: 2, number: 2),
          episode(id: 3, number: 3),
          episode(id: 4, number: 4, isMissing: true),
        ],
        groups: [group('', 0)],
      );

      controller.startSelection(1);
      expect(controller.selectionActive, isTrue);
      expect(controller.selectedIds, {1});

      controller.toggleSelection(2);
      expect(controller.selectedIds, {1, 2});

      controller.toggleSelection(2);
      expect(controller.selectedIds, {1});

      controller.toggleSelection(1);
      expect(controller.selectionActive, isFalse);

      controller.selectAll();
      expect(controller.selectedIds, {1, 2, 3});

      controller.invertSelection();
      expect(controller.selectedIds, isEmpty);

      controller.startSelection(2);
      controller.selectRange(3);
      expect(controller.selectedIds, {2, 3});

      // Missing rows are never selectable and break nothing.
      controller.selectRange(4);
      expect(controller.selectedIds, {2, 3});

      controller.selectAll();
      controller.setFilter(EpisodeFilter.unwatched);
      expect(controller.selectedIds, isEmpty);

      controller.startSelection(1);
      controller.setGroup(null);
      expect(controller.selectionActive, isFalse);
    },
  );

  test(
    'group display name prefers the custom label and falls back to Main',
    () {
      controller.updateData(
        episodes: [episode(id: 1)],
        groups: [
          group('', 0),
          group('Season 1', 1, displayName: 'Arc One'),
          group('Season 2', 2),
        ],
      );
      expect(controller.groupDisplayName(''), 'Main');
      expect(controller.groupDisplayName('Season 1'), 'Arc One');
      expect(controller.groupDisplayName('Season 2'), 'Season 2');
      expect(controller.groupDisplayName('Unknown'), 'Unknown');
    },
  );

  test('extras are hidden by default and hidden selections are dropped', () {
    controller.updateData(
      episodes: [
        episode(id: 1, number: 1),
        episode(id: 2, number: 2),
        episode(id: 3, number: 99, isExtra: true),
      ],
      groups: [group('', 0)],
    );
    expect(controller.showExtras, isFalse);
    expect(controller.visibleEpisodes.map((row) => row.id), [1, 2]);

    controller.setShowExtras(true);
    expect(controller.visibleEpisodes.map((row) => row.id), [1, 2, 3]);

    controller.startSelection(3);
    controller.toggleSelection(1);
    expect(controller.selectedIds, {1, 3});

    // Hiding extras deselects the extra row so bulk actions never touch it.
    controller.setShowExtras(false);
    expect(controller.selectedIds, {1});
    expect(controller.visibleEpisodes.map((row) => row.id), [1, 2]);
  });
}
