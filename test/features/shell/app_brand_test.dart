import 'package:anime_library/features/home/home_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:anime_library/shared/widgets/app_brand_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';

Finder railLabel(String label) {
  return find.descendant(
    of: find.byType(NavigationRail),
    matching: find.text(label),
  );
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(railLabel('Settings'));
  await tester.pumpAndSettle();
}

Image settingsLogo(WidgetTester tester) {
  return tester.widget<Image>(
    find.descendant(of: find.byType(AppFullLogo), matching: find.byType(Image)),
  );
}

void main() {
  testWidgets('AppBrandMark shows only the compact icon when collapsed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppBrandMark())),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as AssetImage;
    expect(provider.assetName, AppBrandMark.iconAsset);
    expect(provider.assetName, 'assets/branding/anime_library_icon.png');
    expect(image.width, 32);
    expect(image.height, 32);
    expect(image.semanticLabel, 'Anime Library');
    expect(find.text('Anime Library'), findsNothing);
  });

  testWidgets('AppBrandMark shows icon and name when extended', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppBrandMark(extended: true))),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, AppBrandMark.iconAsset);
    expect(find.text('Anime Library'), findsOneWidget);
    expect(find.byType(Row), findsOneWidget);
  });

  testWidgets('AppFullLogo uses the full logo asset and requested width', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppFullLogo(width: 180))),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as AssetImage;
    expect(provider.assetName, AppBrandMark.logoAsset);
    expect(provider.assetName, 'assets/branding/anime_library_logo.png');
    expect(image.width, 180);
    expect(image.semanticLabel, 'Anime Library');
  });

  testWidgets('moves the full logo from Home to Settings at width 280', (
    tester,
  ) async {
    await pumpTestApp(tester);

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(AppFullLogo), findsNothing);
    expect(find.byType(AppBrandMark), findsOneWidget);

    final railBrandText = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Anime Library'),
    );
    expect(railBrandText, findsNothing);

    await openSettings(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(AppFullLogo), findsOneWidget);

    final logo = settingsLogo(tester);
    expect((logo.image as AssetImage).assetName, AppBrandMark.logoAsset);
    expect(logo.width, 280);

    await tester.tap(find.byTooltip('Expand navigation'));
    await tester.pumpAndSettle();
    expect(railBrandText, findsOneWidget);
    expect(find.byType(AppFullLogo), findsOneWidget);
    expect(settingsLogo(tester).width, 280);

    await tester.tap(find.byTooltip('Collapse navigation'));
    await tester.pumpAndSettle();
    expect(railBrandText, findsNothing);
    expect(settingsLogo(tester).width, 280);
  });

  testWidgets('Settings keeps the full logo in both themes', (tester) async {
    await pumpTestApp(tester);
    await openSettings(tester);

    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.light,
    );
    expect(find.byType(AppFullLogo), findsOneWidget);
    expect(settingsLogo(tester).width, 280);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.dark,
    );
    expect(find.byType(AppFullLogo), findsOneWidget);
    expect(settingsLogo(tester).width, 280);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.light,
    );
    expect(find.byType(AppFullLogo), findsOneWidget);
  });
}
