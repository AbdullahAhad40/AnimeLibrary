import 'package:anime_library/core/theme/amoled.dart';
import 'package:anime_library/core/theme/porcelain.dart';
import 'package:anime_library/features/home/home_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:anime_library/features/more/more_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';

Future<void> pumpApp(WidgetTester tester) async {
  await pumpTestApp(tester);
}

Finder railLabel(String label) {
  return find.descendant(
    of: find.byType(NavigationRail),
    matching: find.text(label),
  );
}

Future<void> openMore(WidgetTester tester) async {
  await tester.tap(railLabel('More'));
  await tester.pumpAndSettle();
}

Future<void> openSettings(WidgetTester tester) async {
  await openMore(tester);
  await tester.tap(find.byKey(const Key('more-row-settings')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts on Home and navigates between all destinations', (
    tester,
  ) async {
    await pumpApp(tester);

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.destinations, hasLength(3));
    expect(rail.selectedIndex, 0);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('No favourites yet'), findsOneWidget);

    await tester.tap(railLabel('Anime'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Your library is empty'), findsOneWidget);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      1,
    );

    await openMore(tester);
    expect(find.byType(MorePage), findsOneWidget);
    expect(find.byKey(const Key('more-row-settings')), findsOneWidget);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      2,
    );

    await tester.tap(find.byKey(const Key('more-row-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.byType(SegmentedButton<ThemeMode>), findsOneWidget);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      2,
    );

    await tester.tap(railLabel('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('NavigationRail labels expand and collapse', (tester) async {
    await pumpApp(tester);

    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).extended,
      isFalse,
    );
    expect(find.byTooltip('Expand navigation'), findsOneWidget);

    await tester.tap(find.byTooltip('Expand navigation'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).extended,
      isTrue,
    );
    expect(find.byTooltip('Collapse navigation'), findsOneWidget);

    await tester.tap(find.byTooltip('Collapse navigation'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).extended,
      isFalse,
    );
  });

  testWidgets('theme selector switches between System, Light and Dark', (
    tester,
  ) async {
    await pumpApp(tester);
    await openSettings(tester);

    MaterialApp materialApp() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp));
    ThemeData currentTheme() =>
        Theme.of(tester.element(find.byType(SettingsPage)));

    expect(materialApp().themeMode, ThemeMode.system);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(materialApp().themeMode, ThemeMode.dark);
    expect(currentTheme().brightness, Brightness.dark);
    expect(currentTheme().colorScheme.surface, AmoledColors.surface);
    expect(currentTheme().scaffoldBackgroundColor, const Color(0xFF000000));

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(materialApp().themeMode, ThemeMode.light);
    expect(currentTheme().brightness, Brightness.light);
    expect(currentTheme().colorScheme.surface, PorcelainColors.surface);
    expect(currentTheme().scaffoldBackgroundColor, const Color(0xFFF7F5F0));

    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(materialApp().themeMode, ThemeMode.system);
  });

  testWidgets('System theme follows the platform brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await pumpApp(tester);
    expect(
      Theme.of(tester.element(find.byType(HomePage))).brightness,
      Brightness.dark,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(HomePage))).brightness,
      Brightness.light,
    );
  });
}
