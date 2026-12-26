import 'package:anime_library/core/theme/font_licenses.dart';
import 'package:anime_library/features/more/about_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';

Future<void> _setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _openAbout(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('More'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('more-row-about')));
  await tester.pumpAndSettle();
  expect(find.byType(AboutPage), findsOneWidget);
}

void main() {
  testWidgets('About opens the license page with bundled font licenses', (
    tester,
  ) async {
    await _setLargeView(tester);
    registerBundledFontLicenses();
    await pumpTestApp(tester);
    await _openAbout(tester);

    expect(find.byKey(const Key('about-licenses')), findsOneWidget);
    expect(find.text('Open source licenses'), findsOneWidget);
    expect(
      find.text('Licenses for bundled fonts and packages.'),
      findsOneWidget,
    );

    final entry = find.byKey(const Key('about-licenses'));
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();

    final licensePage = find.byType(LicensePage);
    expect(licensePage, findsOneWidget);
    final page = tester.widget<LicensePage>(licensePage);
    expect(page.applicationName, 'Anime Library');
    expect(page.applicationVersion, isNotNull);

    // Package list on the wide license page is a ListView.
    final listView = find.descendant(
      of: licensePage,
      matching: find.byType(ListView),
    );
    expect(listView, findsOneWidget);

    const families = <String, String>{
      'JetBrains Mono': 'The JetBrains Mono Project Authors',
      'Inter': 'The Inter Project Authors',
      'IBM Plex Sans': 'IBM Corp',
      'Atkinson Hyperlegible': 'Braille Institute of America',
      'Noto Sans': 'The Noto Project Authors',
    };
    final masterList = find.descendant(
      of: listView,
      matching: find.byType(Scrollable),
    );
    expect(masterList, findsOneWidget);
    for (final entry in families.entries) {
      final tile = find.descendant(
        of: listView,
        matching: find.text(entry.key),
      );
      await tester.scrollUntilVisible(tile, 200, scrollable: masterList);
      await tester.pumpAndSettle();
      expect(tile, findsOneWidget);

      if (entry.key == 'JetBrains Mono') {
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('SIL Open Font License, Version 1.1'),
          findsWidgets,
        );
        expect(find.textContaining(entry.value), findsWidgets);
      }
    }
  });
}
