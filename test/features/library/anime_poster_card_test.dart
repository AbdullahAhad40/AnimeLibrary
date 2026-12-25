import 'dart:io';

import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/shared/widgets/anime_poster_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

AnimeRecord testAnime({
  int id = 1,
  String title = 'Frieren',
  String watchStatus = WatchStatusValues.none,
  bool isFavorite = false,
  int? videoCount,
  int? episodeCurrent,
  int? episodeTotal,
  String folderPath = r'C:\anime\frieren',
}) {
  final now = DateTime.utc(2025, 1, 1);
  return AnimeRecord(
    id: id,
    title: title,
    folderPath: folderPath,
    thumbnailPath: null,
    description: null,
    episodeCurrent: episodeCurrent,
    episodeTotal: episodeTotal,
    watchStatus: watchStatus,
    isFavorite: isFavorite,
    videoCount: videoCount,
    lastScannedAt: null,
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> pumpCard(
  WidgetTester tester,
  AnimePosterCard card, {
  Size size = const Size(400, 600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(child: SizedBox(width: 180, height: 270, child: card)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AnimePosterCard buildCard({
  AnimeRecord? anime,
  String? posterPath,
  FolderAvailability? folderAvailability,
  EpisodeCounts? episodeCounts,
  VoidCallback? onOpen,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
  bool selectionMode = false,
  bool selected = false,
  VoidCallback? onToggleSelected,
  VoidCallback? onLongPress,
  Key? selectionCheckboxKey,
  bool showMenu = true,
}) {
  final record = anime ?? testAnime();
  return AnimePosterCard(
    key: ValueKey('anime-card-${record.id}'),
    anime: record,
    posterPath: posterPath,
    folderAvailability: folderAvailability,
    episodeCounts: episodeCounts,
    onOpen: onOpen ?? () {},
    onEdit: onEdit ?? () {},
    onDelete: onDelete ?? () {},
    selectionMode: selectionMode,
    selected: selected,
    onToggleSelected: onToggleSelected,
    onLongPress: onLongPress,
    selectionCheckboxKey: selectionCheckboxKey,
    showMenu: showMenu,
  );
}

void main() {
  testWidgets('renders a tonal first-letter placeholder without a poster', (
    tester,
  ) async {
    await pumpCard(tester, buildCard());

    expect(find.byKey(const ValueKey('poster-placeholder-1')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.text('F'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('No progress yet'), findsOneWidget);
  });

  testWidgets('renders a file image when a poster path is available', (
    tester,
  ) async {
    final path = p.join(Directory.systemTemp.path, 'poster.png');
    await pumpCard(tester, buildCard(posterPath: path));

    final image = tester.widget<Image>(find.byType(Image));
    final resize = image.image as ResizeImage;
    expect(resize.width, 400);
    expect(resize.height, isNull);
    final provider = resize.imageProvider as FileImage;
    expect(provider.file.path, path);
    expect(image.fit, BoxFit.cover);
    expect(image.errorBuilder, isNotNull);
    expect(find.byKey(const ValueKey('poster-placeholder-1')), findsNothing);
  });

  testWidgets('errorBuilder renders the tonal placeholder', (tester) async {
    await pumpCard(tester, buildCard(posterPath: 'broken-poster-path'));

    final image = tester.widget<Image>(find.byType(Image));
    final fallback = image.errorBuilder!(
      tester.element(find.byType(Image)),
      StateError('decode failed'),
      StackTrace.empty,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 180, height: 270, child: fallback),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('poster-placeholder-1')), findsOneWidget);
    expect(find.text('F'), findsOneWidget);
  });

  testWidgets('shows favourite, watch status, and no-episode badges', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(
          title: 'Frieren',
          isFavorite: true,
          watchStatus: WatchStatusValues.watching,
          videoCount: 0,
          episodeCurrent: 3,
          episodeTotal: 12,
        ),
        folderAvailability: FolderAvailability.exists,
      ),
    );

    expect(find.byKey(const ValueKey('favourite-indicator-1')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('watch-status-indicator-1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('no-episodes-chip-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('missing-folder-chip-1')), findsNothing);
    expect(find.text('No episodes'), findsOneWidget);
    expect(find.text('Folder missing'), findsNothing);
    expect(find.text('Watching \u00B7 3 / 12 episodes'), findsOneWidget);
  });

  testWidgets('shows the missing-folder badge and suppresses No episodes', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(
          title: 'Frieren',
          isFavorite: true,
          watchStatus: WatchStatusValues.watching,
          videoCount: 0,
          episodeCurrent: 3,
          episodeTotal: 12,
        ),
        folderAvailability: FolderAvailability.missing,
      ),
    );

    expect(find.byKey(const ValueKey('favourite-indicator-1')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('watch-status-indicator-1')),
      findsOneWidget,
    );
    // The cached zero from an older scan must not be presented as a current
    // "No episodes" result while the folder is missing.
    expect(find.byKey(const ValueKey('no-episodes-chip-1')), findsNothing);
    expect(find.text('No episodes'), findsNothing);
    expect(find.byKey(const ValueKey('missing-folder-chip-1')), findsOneWidget);
    expect(find.text('Folder missing'), findsOneWidget);
    expect(find.text('Watching \u00B7 3 / 12 episodes'), findsOneWidget);
    expect(
      find.byTooltip('Folder not found: C:\\anime\\frieren'),
      findsOneWidget,
    );
  });

  testWidgets('shows the watched/total progress chip and bottom bar', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(videoCount: 25),
        episodeCounts: const EpisodeCounts(watched: 12, total: 25),
      ),
    );

    expect(
      find.byKey(const ValueKey('episode-progress-chip-1')),
      findsOneWidget,
    );
    expect(find.text('12/25'), findsOneWidget);
    expect(find.byTooltip('12 of 25 episodes watched'), findsOneWidget);
    final bar = find.byKey(const ValueKey('episode-progress-bar-1'));
    expect(bar, findsOneWidget);
    expect(
      tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: bar,
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .widthFactor,
      closeTo(12 / 25, 0.0001),
    );
  });

  testWidgets('hides the progress chip and bar when there are no episodes', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(videoCount: 0),
        episodeCounts: EpisodeCounts.empty,
      ),
    );
    expect(find.byKey(const ValueKey('episode-progress-chip-1')), findsNothing);
    expect(find.byKey(const ValueKey('episode-progress-bar-1')), findsNothing);

    // Also hidden while the counts stream has not delivered data yet.
    await pumpCard(tester, buildCard(anime: testAnime(videoCount: 3)));
    expect(find.byKey(const ValueKey('episode-progress-chip-1')), findsNothing);
    expect(find.byKey(const ValueKey('episode-progress-bar-1')), findsNothing);
  });

  testWidgets('keeps No episodes when the folder state is unknown', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(videoCount: 0),
        folderAvailability: FolderAvailability.unknown,
      ),
    );

    expect(find.byKey(const ValueKey('no-episodes-chip-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('missing-folder-chip-1')), findsNothing);
  });

  testWidgets('hides badges for none, non-missing, and non-zero states', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(videoCount: 4),
        folderAvailability: FolderAvailability.unknown,
      ),
    );

    expect(find.byKey(const ValueKey('favourite-indicator-1')), findsNothing);
    expect(
      find.byKey(const ValueKey('watch-status-indicator-1')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('no-episodes-chip-1')), findsNothing);
    expect(find.byKey(const ValueKey('missing-folder-chip-1')), findsNothing);
  });

  testWidgets('opens the anime when the card is tapped', (tester) async {
    var opened = 0;
    await pumpCard(tester, buildCard(onOpen: () => opened++));

    await tester.tap(find.byKey(const ValueKey('anime-card-1')));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('menu offers Edit and Delete without opening the card', (
    tester,
  ) async {
    var opened = 0;
    var edits = 0;
    var deletes = 0;
    await pumpCard(
      tester,
      buildCard(
        onOpen: () => opened++,
        onEdit: () => edits++,
        onDelete: () => deletes++,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('anime-menu-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('anime-menu-edit-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('anime-menu-delete-1')), findsOneWidget);
    expect(opened, 0);

    await tester.tap(find.byKey(const ValueKey('anime-menu-edit-1')));
    await tester.pumpAndSettle();
    expect(edits, 1);

    await tester.tap(find.byKey(const ValueKey('anime-menu-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('anime-menu-delete-1')));
    await tester.pumpAndSettle();
    expect(deletes, 1);
    expect(opened, 0);
  });

  testWidgets('hover scales the card and restores it on exit', (tester) async {
    await pumpCard(tester, buildCard());
    final scaleFinder = find.byKey(const ValueKey('anime-card-scale-1'));

    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(
      location: tester.getCenter(find.byKey(const ValueKey('anime-card-1'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.03);

    await gesture.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1.0);
  });

  testWidgets('card is keyboard focusable and exposes combined semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(
          isFavorite: true,
          watchStatus: WatchStatusValues.completed,
          videoCount: 0,
        ),
        folderAvailability: FolderAvailability.missing,
      ),
    );

    final inkWell = tester.widget<InkWell>(
      find
          .descendant(
            of: find.byKey(const ValueKey('anime-card-1')),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(inkWell.onFocusChange, isNotNull);
    expect(inkWell.canRequestFocus, isTrue);

    final label = tester
        .getSemantics(find.byKey(const ValueKey('anime-card-1')))
        .label;
    expect(label, contains('Frieren'));
    expect(label, contains('Favourite'));
    expect(label, contains('Completed'));
    expect(label, isNot(contains('No episodes')));
    expect(label, contains('Folder missing'));
    semantics.dispose();
  });

  testWidgets('semantics label includes No episodes when the folder exists', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(
          isFavorite: true,
          watchStatus: WatchStatusValues.completed,
          videoCount: 0,
        ),
        folderAvailability: FolderAvailability.exists,
      ),
    );

    final label = tester
        .getSemantics(find.byKey(const ValueKey('anime-card-1')))
        .label;
    expect(label, contains('Favourite'));
    expect(label, contains('Completed'));
    expect(label, contains('No episodes'));
    expect(label, isNot(contains('Folder missing')));
    semantics.dispose();
  });

  testWidgets('uses the first rune for emoji titles without crashing', (
    tester,
  ) async {
    await pumpCard(tester, buildCard(anime: testAnime(title: '🎬 Emoji Show')));

    expect(find.text('🎬'), findsOneWidget);
    expect(find.text('🎬 Emoji Show'), findsOneWidget);
  });

  testWidgets('truncates long titles to two lines', (tester) async {
    await pumpCard(
      tester,
      buildCard(
        anime: testAnime(
          title: 'A Very Long Anime Title That Keeps Going And Going And Going',
        ),
      ),
    );

    final title = tester.widget<Text>(find.textContaining('A Very Long Anime'));
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
  });

  testWidgets(
    'selection mode taps toggle instead of opening and hides the menu',
    (tester) async {
      final semantics = tester.ensureSemantics();
      var opened = 0;
      var toggled = 0;
      await pumpCard(
        tester,
        buildCard(
          onOpen: () => opened++,
          selectionMode: true,
          onToggleSelected: () => toggled++,
        ),
      );

      expect(find.byKey(const ValueKey('home-card-checkbox-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('anime-menu-1')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('home-card-checkbox-1'))).label,
        'Select anime',
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('anime-card-1'))).label,
        isNot(contains('Selected')),
      );

      await tester.tap(find.byKey(const ValueKey('anime-card-1')));
      await tester.pumpAndSettle();
      expect(toggled, 1);
      expect(opened, 0);

      await pumpCard(
        tester,
        buildCard(
          selectionMode: true,
          selected: true,
          onToggleSelected: () => toggled++,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('home-card-checkbox-1'))).label,
        'Deselect anime',
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('anime-card-1'))).label,
        contains('Selected'),
      );
      final checkbox = tester.widget<Checkbox>(
        find.byKey(const ValueKey('home-card-checkbox-1')),
      );
      expect(checkbox.value, isTrue);
      semantics.dispose();
    },
  );

  testWidgets('selection checkbox key can be overridden', (tester) async {
    await pumpCard(
      tester,
      buildCard(
        selectionMode: true,
        selectionCheckboxKey: const ValueKey('library-card-checkbox-1'),
      ),
    );

    expect(
      find.byKey(const ValueKey('library-card-checkbox-1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('home-card-checkbox-1')), findsNothing);
  });
}
