import 'package:anime_library/core/constants/video_extensions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('kVideoExtensions', () {
    test('contains exactly the 13 supported lowercase extensions', () {
      expect(kVideoExtensions, {
        'mkv',
        'mp4',
        'avi',
        'mov',
        'wmv',
        'flv',
        'webm',
        'm4v',
        'ts',
        'mpg',
        'mpeg',
        'ogm',
        'm2ts',
      });
      for (final extension in kVideoExtensions) {
        expect(extension, extension.toLowerCase(), reason: extension);
        expect(extension.startsWith('.'), isFalse, reason: extension);
      }
    });
  });

  group('isSupportedVideoFileName', () {
    test('accepts every supported extension in any case', () {
      for (final extension in kVideoExtensions) {
        expect(
          isSupportedVideoFileName('episode.$extension'),
          isTrue,
          reason: extension,
        );
        expect(
          isSupportedVideoFileName('Episode.${extension.toUpperCase()}'),
          isTrue,
          reason: extension,
        );
      }
      expect(isSupportedVideoFileName('Show.MkV'), isTrue);
      expect(isSupportedVideoFileName(r'C:\anime\Show\Episode 01.MP4'), isTrue);
    });

    test('rejects non-video files, missing extensions, and trailing dots', () {
      const rejected = [
        'archive.zip',
        'archive.rar',
        'notes.txt',
        'subs.srt',
        'poster.jpg',
        'download.part',
        'noextension',
        'trailingdot.',
        '.mkv',
        'video.mp4.tmp',
        'sample.mkv.backup',
        ' ',
        '',
      ];
      for (final name in rejected) {
        expect(isSupportedVideoFileName(name), isFalse, reason: name);
      }
    });

    test('only considers the final extension', () {
      expect(isSupportedVideoFileName('episode.mkv.backup'), isFalse);
      expect(isSupportedVideoFileName('episode.backup.mkv'), isTrue);
    });
  });
}
