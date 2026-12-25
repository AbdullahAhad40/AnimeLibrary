import 'package:anime_library/shared/widgets/bulk_delete_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpHarness(
    WidgetTester tester,
    void Function(bool result) onResult,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  final result = await showBulkDeleteAnimeDialog(
                    context,
                    count: 3,
                  );
                  onResult(result);
                },
                child: const Text('Open dialog'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('states only library entries and managed thumbnails are removed', (
    tester,
  ) async {
    bool? result;
    await pumpHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsOneWidget);
    expect(find.text('Delete selected anime?'), findsOneWidget);
    expect(
      find.textContaining('Remove 3 selected anime from your library?'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Only library entries and managed thumbnails'),
      findsOneWidget,
    );
    expect(find.textContaining('season poster thumbnails'), findsOneWidget);
    expect(
      find.textContaining(
        'original anime folders and video files are never deleted, '
        'moved, renamed, or modified',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('bulk-delete-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsNothing);
    expect(result, isFalse);
  });

  testWidgets('confirming returns true', (tester) async {
    bool? result;
    await pumpHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bulk-delete-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsNothing);
    expect(result, isTrue);
  });
}
