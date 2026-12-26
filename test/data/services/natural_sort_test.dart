import 'package:anime_library/data/services/natural_sort.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('compareNatural', () {
    test('orders digit runs by numeric value', () {
      final names = [
        'episode10.mp4',
        'episode2.mp4',
        'episode1.mp4',
        'episode20.mp4',
      ];
      names.sort(compareNatural);
      expect(names, [
        'episode1.mp4',
        'episode2.mp4',
        'episode10.mp4',
        'episode20.mp4',
      ]);
    });

    test('is case-insensitive and handles leading zeros', () {
      final names = ['EP03.mkv', 'ep02.mkv', 'Ep1.mkv', 'ep010.mkv'];
      names.sort(compareNatural);
      expect(names.take(3), ['Ep1.mkv', 'ep02.mkv', 'EP03.mkv']);
      // ep010 and ep10 are numerically equal; the original string breaks ties
      // deterministically.
      expect(names.sublist(2), hasLength(2));
      expect(compareNatural('ep010', 'ep10'), isNot(0));
    });

    test('compares multiple number groups in sequence', () {
      final names = ['S2 E10', 'S2 E2', 'S1 E3', 'S10 E1'];
      names.sort(compareNatural);
      expect(names, ['S1 E3', 'S2 E2', 'S2 E10', 'S10 E1']);
    });

    test('is a total order for equal values', () {
      expect(compareNatural('Same', 'Same'), 0);
      expect(compareNatural('abc', 'ABC'), isNot(0));
      expect(compareNatural('abc', 'ABC'), -compareNatural('ABC', 'abc'));
    });
  });

  group('compareEpisodeGroupKeys', () {
    test('puts the main folder first then sorts naturally', () {
      final keys = ['Season 10', '', 'Season 2', 'Season 1', 'Specials'];
      keys.sort(compareEpisodeGroupKeys);
      expect(keys, ['', 'Season 1', 'Season 2', 'Season 10', 'Specials']);
    });
  });

  group('parseEpisodeNumber', () {
    test('parses S01E02 pattern with highest priority', () {
      expect(parseEpisodeNumber('[Group] Show S02E05 1080p'), 5);
      expect(parseEpisodeNumber('Show S1E12'), 12);
      expect(parseEpisodeNumber('show s01e07 [A1B2C3D4]'), 7);
    });

    test('parses E and EP markers', () {
      expect(parseEpisodeNumber('Show E01'), 1);
      expect(parseEpisodeNumber('Show EP 12'), 12);
      expect(parseEpisodeNumber('Show Ep. 4 720p'), 4);
      expect(parseEpisodeNumber('Show.E09'), 9);
    });

    test('parses dash numbers with optional version suffix', () {
      expect(parseEpisodeNumber('Show - 01 [1080p]'), 1);
      expect(parseEpisodeNumber('Show - 12v2 720p x264'), 12);
      expect(parseEpisodeNumber('Show - 05.5'), 5.5);
    });

    test('removes underscore-delimited audio and video metadata', () {
      expect(parseEpisodeNumber('Show_01_480p'), 1);
      expect(parseEpisodeNumber('Show_01_720p'), 1);
      expect(parseEpisodeNumber('Show_01_1080p'), 1);
      expect(parseEpisodeNumber('Show_01_2160p'), 1);
      expect(parseEpisodeNumber('Show_01_4K'), 1);
      expect(parseEpisodeNumber('Show_01_BD_1080p_x265_10bit_AAC_FFF'), 1);
      expect(parseEpisodeNumber('Show_01_x264_720p_10bit'), 1);
      expect(parseEpisodeNumber('Show_2.5_1080p'), 2.5);
      expect(parseEpisodeNumber('Show_1080p'), isNull);
      expect(parseEpisodeNumber('Show_1080p_x264'), isNull);
      expect(parseEpisodeNumber('Show_4K'), isNull);
    });

    test('parses underscore-delimited markers and separators', () {
      expect(parseEpisodeNumber('AnimePahe_Aldnoah_Zero_-_01_BD_1080p_FFF'), 1);
      expect(
        parseEpisodeNumber('AnimePahe_Tsugumomo_-_01_720p_HorribleSubs'),
        1,
      );
      expect(
        parseEpisodeNumber('AnimePahe_Buddy_Complex_-_01_BD_720p_SallySubs'),
        1,
      );
      expect(parseEpisodeNumber('Show_01_1080p'), 1);
      expect(parseEpisodeNumber('Show_E09_1080p'), 9);
      expect(parseEpisodeNumber('Show.E09_1080p'), 9);
      expect(parseEpisodeNumber('Show_EP_12_1080p'), 12);
      expect(parseEpisodeNumber('Show - 12v2_1080p'), 12);
      expect(parseEpisodeNumber('Show - 05.5v2_1080p'), 5.5);
    });

    test('parses bracketed numbers after noise removal', () {
      expect(parseEpisodeNumber('Show [05] [1080p]'), 5);
      expect(parseEpisodeNumber('Show [07]'), 7);
    });

    test('falls back to the last standalone number', () {
      expect(parseEpisodeNumber('Episode 12'), 12);
      expect(parseEpisodeNumber('Show 2 1080p x265 10bit AAC'), 2);
      expect(parseEpisodeNumber('Show (2021) 03'), 3);
      expect(parseEpisodeNumber('Show 05.5 (2020)'), 5.5);
    });

    test('returns null when there is no number', () {
      expect(parseEpisodeNumber('Show Name'), isNull);
      expect(parseEpisodeNumber('Show 1080p x264'), isNull);
      expect(parseEpisodeNumber(''), isNull);
    });
  });

  group('isExtraEpisodeName', () {
    test('detects common extra markers', () {
      expect(isExtraEpisodeName('NCOP1'), isTrue);
      expect(isExtraEpisodeName('NCED'), isTrue);
      expect(isExtraEpisodeName('Creditless Opening'), isTrue);
      expect(isExtraEpisodeName('Trailer'), isTrue);
      expect(isExtraEpisodeName('PV 2'), isTrue);
      expect(isExtraEpisodeName('CM 01'), isTrue);
      expect(isExtraEpisodeName('Sample'), isTrue);
      expect(isExtraEpisodeName('Menu'), isTrue);
      expect(isExtraEpisodeName('Preview'), isTrue);
      expect(isExtraEpisodeName('Extras 01'), isTrue);
      expect(isExtraEpisodeName('Extra'), isTrue);
    });

    test('does not treat regular episodes or specials as extras', () {
      expect(isExtraEpisodeName('Episode 01'), isFalse);
      expect(isExtraEpisodeName('Show - 12'), isFalse);
      expect(isExtraEpisodeName('Special 01'), isFalse);
      expect(isExtraEpisodeName('Special'), isFalse);
      expect(isExtraEpisodeName('Extraterrestrial'), isFalse);
    });
  });
}
