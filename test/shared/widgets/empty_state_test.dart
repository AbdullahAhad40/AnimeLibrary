import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/shared/widgets/empty_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders icon, title and message', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: EmptyState(
            icon: Icons.inbox_outlined,
            title: 'Nothing here',
            message: 'Items will appear here later.',
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Items will appear here later.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('renders and triggers an optional action', (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: EmptyState(
            icon: Icons.folder_off_outlined,
            title: 'Folder missing',
            message: 'Re-link this folder to continue.',
            action: FilledButton(
              onPressed: () => tapped = true,
              child: const Text('Re-link folder'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Re-link folder'));
    await tester.pump();

    expect(tapped, isTrue);
  });
}
