import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/shared/widgets/anime_selection_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AnimeSelectionBar _bar({
  required List<String> taps,
  bool actionsEnabled = true,
  int selectedCount = 2,
}) {
  return AnimeSelectionBar(
    countKey: const Key('test-count'),
    selectedCount: selectedCount,
    actions: [
      AnimeSelectionAction(
        key: const Key('action-add'),
        label: 'Add to collections',
        icon: Icons.playlist_add_rounded,
        onPressed: () => taps.add('add'),
        isEnabled: actionsEnabled,
        emphasis: AnimeSelectionActionEmphasis.tonal,
      ),
      AnimeSelectionAction(
        key: const Key('action-remove'),
        label: 'Remove from Home',
        icon: Icons.remove_circle_outline,
        onPressed: () => taps.add('remove'),
        isEnabled: actionsEnabled,
        emphasis: AnimeSelectionActionEmphasis.outlined,
        tone: AnimeSelectionActionTone.destructive,
      ),
      AnimeSelectionAction(
        key: const Key('action-done'),
        label: 'Done',
        icon: Icons.done_rounded,
        onPressed: () => taps.add('done'),
        emphasis: AnimeSelectionActionEmphasis.text,
      ),
    ],
  );
}

Future<void> _pumpBar(
  WidgetTester tester, {
  required double width,
  required List<String> taps,
  bool actionsEnabled = true,
  int selectedCount = 2,
}) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: _bar(
              taps: taps,
              actionsEnabled: actionsEnabled,
              selectedCount: selectedCount,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('wide layout at or above the 720 breakpoint', () {
    for (final width in [720.0, 900.0]) {
      testWidgets('shows the count and labeled buttons at width $width', (
        tester,
      ) async {
        final taps = <String>[];
        await _pumpBar(tester, width: width, taps: taps);

        expect(tester.takeException(), isNull);
        expect(
          tester.widget<Text>(find.byKey(const Key('test-count'))).data,
          '2 selected',
        );
        for (final label in ['Add to collections', 'Remove from Home', 'Done']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.byKey(const Key('action-add')), findsOneWidget);
        expect(find.byKey(const Key('action-remove')), findsOneWidget);
        expect(find.byKey(const Key('action-done')), findsOneWidget);
        expect(
          tester.widget(find.byKey(const Key('action-add'))),
          isA<FilledButton>(),
        );
        expect(
          tester.widget(find.byKey(const Key('action-remove'))),
          isA<OutlinedButton>(),
        );
        expect(
          tester.widget(find.byKey(const Key('action-done'))),
          isA<TextButton>(),
        );
        expect(find.byType(IconButton), findsNothing);
        expect(find.byType(SingleChildScrollView), findsNothing);

        await tester.tap(find.byKey(const Key('action-add')));
        await tester.tap(find.byKey(const Key('action-remove')));
        await tester.tap(find.byKey(const Key('action-done')));
        expect(taps, ['add', 'remove', 'done']);
      });
    }

    testWidgets('keeps action order left to right and wraps without overflow', (
      tester,
    ) async {
      final taps = <String>[];
      await _pumpBar(tester, width: 900, taps: taps);

      // The rendered widget order matches the declared action order.
      final orderedKeys = tester
          .widgetList(
            find.descendant(
              of: find.byType(AnimeSelectionBar),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is FilledButton ||
                    widget is OutlinedButton ||
                    widget is TextButton,
              ),
            ),
          )
          .map((widget) => widget.key)
          .toList();
      expect(orderedKeys, [
        const Key('action-add'),
        const Key('action-remove'),
        const Key('action-done'),
      ]);
      // Actions fill left to right on the first row before wrapping.
      final addRect = tester.getRect(find.byKey(const Key('action-add')));
      final removeRect = tester.getRect(find.byKey(const Key('action-remove')));
      expect(addRect.left, lessThan(removeRect.left));
      expect(addRect.top, removeRect.top);

      // A narrow-but-wide window wraps the buttons without scrolling.
      await _pumpBar(tester, width: 720, taps: taps);
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.text('Add to collections'), findsOneWidget);
      expect(find.text('Remove from Home'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      for (final key in ['action-add', 'action-remove', 'action-done']) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(720));
      }
    });

    testWidgets('disables actions and marks destructive buttons with error', (
      tester,
    ) async {
      final taps = <String>[];
      await _pumpBar(tester, width: 900, taps: taps, actionsEnabled: false);

      final add = tester.widget<FilledButton>(
        find.byKey(const Key('action-add')),
      );
      final remove = tester.widget<OutlinedButton>(
        find.byKey(const Key('action-remove')),
      );
      final context = tester.element(find.byKey(const Key('action-remove')));
      final error = Theme.of(context).colorScheme.error;

      expect(add.onPressed, isNull);
      expect(remove.onPressed, isNull);
      expect(
        remove.style?.foregroundColor?.resolve(<WidgetState>{}),
        error,
      );
      await tester.tap(find.byKey(const Key('action-add')), warnIfMissed: false);
      await tester.tap(
        find.byKey(const Key('action-remove')),
        warnIfMissed: false,
      );
      expect(taps, isEmpty);
    });
  });

  group('compact layout below the 720 breakpoint', () {
    for (final width in [719.0, 640.0, 360.0]) {
      testWidgets('uses icon buttons with tooltips at width $width', (
        tester,
      ) async {
        final taps = <String>[];
        await _pumpBar(tester, width: width, taps: taps);

        expect(tester.takeException(), isNull);
        expect(
          tester.widget<Text>(find.byKey(const Key('test-count'))).data,
          '2 selected',
        );
        expect(find.byType(SingleChildScrollView), findsNothing);
        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(OutlinedButton), findsNothing);
        expect(find.byType(TextButton), findsNothing);

        const expected = <String, String>{
          'action-add': 'Add to collections',
          'action-remove': 'Remove from Home',
          'action-done': 'Done',
        };
        for (final entry in expected.entries) {
          final finder = find.byKey(Key(entry.key));
          expect(finder, findsOneWidget);
          final button = tester.widget<IconButton>(finder);
          expect(button.tooltip, entry.value);
          expect(
            find.descendant(of: finder, matching: find.text(entry.value)),
            findsNothing,
          );
          // Buttons stay inside the viewport when they wrap to new rows.
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
          expect(rect.bottom, lessThanOrEqualTo(600));
          expect(rect.width, greaterThanOrEqualTo(40));
          expect(rect.height, greaterThanOrEqualTo(40));
        }

        await tester.tap(find.byKey(const Key('action-add')));
        await tester.tap(find.byKey(const Key('action-remove')));
        await tester.tap(find.byKey(const Key('action-done')));
        expect(taps, ['add', 'remove', 'done']);
      });

      testWidgets('exposes accessible semantics and disabled states at $width', (
        tester,
      ) async {
        final taps = <String>[];
        await _pumpBar(tester, width: width, taps: taps, actionsEnabled: false);
        final handle = tester.ensureSemantics();

        const expected = <String, String>{
          'action-add': 'Add to collections',
          'action-remove': 'Remove from Home',
          'action-done': 'Done',
        };
        for (final entry in expected.entries) {
          final semantics = tester.getSemantics(find.byKey(Key(entry.key)));
          expect(semantics.label, contains(entry.value));
        }

        final add = tester.widget<IconButton>(
          find.byKey(const Key('action-add')),
        );
        final remove = tester.widget<IconButton>(
          find.byKey(const Key('action-remove')),
        );
        final done = tester.widget<IconButton>(
          find.byKey(const Key('action-done')),
        );
        expect(add.onPressed, isNull);
        expect(remove.onPressed, isNull);
        expect(done.onPressed, isNotNull);
        // Destructive styling only applies while the action is enabled.
        expect(remove.color, isNull);

        await tester.tap(find.byKey(const Key('action-add')), warnIfMissed: false);
        await tester.tap(
          find.byKey(const Key('action-remove')),
          warnIfMissed: false,
        );
        await tester.tap(find.byKey(const Key('action-done')));
        expect(taps, ['done']);

        // Enabled destructive icon buttons use the theme error color.
        await _pumpBar(tester, width: width, taps: taps);
        final themedContext = tester.element(
          find.byKey(const Key('action-remove')),
        );
        expect(
          tester.widget<IconButton>(find.byKey(const Key('action-remove'))).color,
          Theme.of(themedContext).colorScheme.error,
        );
        expect(
          tester.widget<IconButton>(find.byKey(const Key('action-add'))).color,
          isNull,
        );
        handle.dispose();
      });
    }
  });
}
