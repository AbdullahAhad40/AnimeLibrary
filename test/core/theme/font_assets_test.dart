import 'dart:io';

import 'package:anime_library/core/theme/app_font.dart';
import 'package:flutter_test/flutter_test.dart';

const _expectedCopyrights = <AppFont, List<String>>{
  AppFont.jetbrainsMono: <String>['The JetBrains Mono Project Authors'],
  AppFont.inter: <String>['The Inter Project Authors'],
  AppFont.ibmPlexSans: <String>['IBM Corp', 'Reserved Font Name "Plex"'],
  AppFont.atkinsonHyperlegible: <String>['Braille Institute of America'],
  AppFont.notoSans: <String>['The Noto Project Authors'],
};

void main() {
  test('every catalog font file and license asset exists on disk', () {
    final catalogAssets = <String>{};
    for (final font in AppFont.values) {
      final licenseAsset = font.licenseAsset;
      if (font.isBundled) {
        expect(licenseAsset, isNotNull);
        final licenseFile = File(licenseAsset!);
        expect(
          licenseFile.existsSync(),
          isTrue,
          reason: 'missing license asset $licenseAsset',
        );
        expect(licenseFile.lengthSync(), greaterThan(0));
      }
      for (final file in font.fonts) {
        catalogAssets.add(file.asset);
        final fontFile = File(file.asset);
        expect(
          fontFile.existsSync(),
          isTrue,
          reason: 'missing font asset ${file.asset}',
        );
        expect(fontFile.lengthSync(), greaterThan(0));
      }
    }

    final diskTtfs = Directory('assets/fonts')
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.path.replaceAll('\\', '/'))
        .where((path) => path.endsWith('.ttf'))
        .toSet();
    expect(diskTtfs, catalogAssets);
    expect(diskTtfs, hasLength(18));
  });

  test('pubspec declares every catalog family, file, weight, and license', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    expect(pubspec, contains('assets/fonts/licenses/'));
    for (final font in AppFont.values) {
      if (!font.isBundled) {
        continue;
      }
      expect(
        RegExp(
          'family:\\s*${RegExp.escape(font.family!)}',
          multiLine: true,
        ).hasMatch(pubspec),
        isTrue,
        reason: 'pubspec missing family ${font.family}',
      );
      for (final file in font.fonts) {
        final declaration = RegExp(
          '${RegExp.escape(file.asset)}\\s+weight:\\s+${file.weight}',
          multiLine: true,
        );
        expect(
          declaration.hasMatch(pubspec),
          isTrue,
          reason: 'pubspec missing ${file.asset} at weight ${file.weight}',
        );
      }
    }
    expect(pubspec, isNot(contains('AtkinsonHyperlegible-Medium')));
    expect(pubspec, isNot(contains('AtkinsonHyperlegible-SemiBold')));
    expect(pubspec, isNot(contains('AtkinsonHyperlegibleNext')));
    expect(pubspec, isNot(contains('Atkinson Hyperlegible Next')));
  });

  test('bundled licenses contain OFL 1.1 text and family copyrights', () {
    for (final font in AppFont.values.where((font) => font.isBundled)) {
      final text = File(font.licenseAsset!).readAsStringSync();
      expect(
        text,
        contains('SIL Open Font License, Version 1.1'),
        reason: '${font.id} license missing OFL version',
      );
      expect(
        text,
        contains('Copyright'),
        reason: '${font.id} license missing copyright',
      );
      expect(
        RegExp('PERMISSION (?:&|AND) CONDITIONS').hasMatch(text),
        isTrue,
        reason: '${font.id} license missing permission conditions',
      );
      for (final copyright in _expectedCopyrights[font]!) {
        expect(
          text,
          contains(copyright),
          reason: '${font.id} license missing "$copyright"',
        );
      }
    }
  });
}
