import 'package:anime_library/shared/widgets/app_brand_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';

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

  testWidgets(
    'shell sidebar uses the compact brand mark that extends with the rail',
    (tester) async {
      await pumpTestApp(tester);

      expect(find.byType(AppFullLogo), findsOneWidget);
      expect(find.byType(AppBrandMark), findsOneWidget);
      final railBrandText = find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Anime Library'),
      );
      expect(railBrandText, findsNothing);

      await tester.tap(find.byTooltip('Expand navigation'));
      await tester.pumpAndSettle();
      expect(railBrandText, findsOneWidget);

      await tester.tap(find.byTooltip('Collapse navigation'));
      await tester.pumpAndSettle();
      expect(railBrandText, findsNothing);
    },
  );
}
