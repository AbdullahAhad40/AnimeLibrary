import 'package:anime_library/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('application starts with the navigation shell', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: AnimeLibraryApp()));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Anime Library');
    expect(app.debugShowCheckedModeBanner, isFalse);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('No favourites yet'), findsOneWidget);
  });
}
