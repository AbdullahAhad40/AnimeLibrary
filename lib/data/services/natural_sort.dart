import 'package:path/path.dart' as p;

/// Natural, case-insensitive ordering for file and season names.
///
/// Runs of digits are compared by their numeric value, so `episode2` sorts
/// before `episode10`. When two names are equal ignoring case, the original
/// strings break the tie so the order is always deterministic.
int compareNatural(String a, String b) {
  final left = a.toLowerCase();
  final right = b.toLowerCase();
  var i = 0;
  var j = 0;

  while (i < left.length && j < right.length) {
    final leftCode = left.codeUnitAt(i);
    final rightCode = right.codeUnitAt(j);
    final leftIsDigit = _isDigit(leftCode);
    final rightIsDigit = _isDigit(rightCode);

    if (leftIsDigit && rightIsDigit) {
      final leftStart = i;
      while (i < left.length && _isDigit(left.codeUnitAt(i))) {
        i++;
      }
      final rightStart = j;
      while (j < right.length && _isDigit(right.codeUnitAt(j))) {
        j++;
      }

      // Skip leading zeros so "007" and "7" compare by value, not length.
      var leftSignificant = leftStart;
      while (leftSignificant < i - 1 &&
          left.codeUnitAt(leftSignificant) == _zeroCode) {
        leftSignificant++;
      }
      var rightSignificant = rightStart;
      while (rightSignificant < j - 1 &&
          right.codeUnitAt(rightSignificant) == _zeroCode) {
        rightSignificant++;
      }

      final leftLength = i - leftSignificant;
      final rightLength = j - rightSignificant;
      if (leftLength != rightLength) {
        return leftLength.compareTo(rightLength);
      }
      final digitComparison = left
          .substring(leftSignificant, i)
          .compareTo(right.substring(rightSignificant, j));
      if (digitComparison != 0) {
        return digitComparison;
      }
      continue;
    }

    if (leftCode != rightCode) {
      return leftCode.compareTo(rightCode);
    }
    i++;
    j++;
  }

  if (i < left.length) {
    return 1;
  }
  if (j < right.length) {
    return -1;
  }
  return a.compareTo(b);
}

const int _zeroCode = 0x30;

bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

/// Ordering for season group keys. The main folder (`''`) always comes first,
/// followed by the remaining keys in natural order.
int compareEpisodeGroupKeys(String a, String b) {
  if (a == b) {
    return 0;
  }
  if (a.isEmpty) {
    return -1;
  }
  if (b.isEmpty) {
    return 1;
  }
  return compareNatural(a, b);
}

/// Returns the user-facing name of an episode group.
///
/// A custom display name wins; otherwise the main folder (`''`) is shown as
/// "Main" and season folders use their folder name.
String episodeGroupDisplayName(String groupKey, String? displayName) {
  final trimmed = displayName?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    return trimmed;
  }
  return groupKey.isEmpty ? 'Main' : groupKey;
}

/// Returns [fileName] without its final extension, used for display and
/// episode-number parsing.
String episodeBaseName(String fileName) {
  final extension = p.extension(fileName);
  if (extension.isEmpty || extension == '.') {
    return fileName;
  }
  return fileName.substring(0, fileName.length - extension.length);
}

// Treat underscores as token separators too, unlike regex word boundaries.
const String _tokenBoundaryStart = r'(?<![A-Za-z0-9])';
const String _tokenBoundaryEnd = r'(?![A-Za-z0-9])';

// Tokens that describe video encoding rather than the episode number.
final List<RegExp> _noisePatterns = <RegExp>[
  RegExp(
    '$_tokenBoundaryStart(?:480p|720p|1080p|2160p|4k)$_tokenBoundaryEnd',
    caseSensitive: false,
  ),
  RegExp(
    '$_tokenBoundaryStart(?:x264|x265|h\\.?264|h\\.?265|hevc|av1|10bit)'
    '$_tokenBoundaryEnd',
    caseSensitive: false,
  ),
  RegExp(
    '$_tokenBoundaryStart(?:aac|flac|dts)$_tokenBoundaryEnd',
    caseSensitive: false,
  ),
  RegExp(r'\[[0-9A-Fa-f]{6,12}\]'),
  RegExp(r'\((?:19|20)\d{2}\)'),
];

final RegExp _seasonEpisodePattern = RegExp(
  r'S\d+E(\d{1,4}(?:\.\d+)?)',
  caseSensitive: false,
);
final RegExp _episodeMarkerPattern = RegExp(
  '${_tokenBoundaryStart}E(?:P)?[._\\s]*(\\d{1,4}(?:\\.\\d+)?)'
  '$_tokenBoundaryEnd',
  caseSensitive: false,
);
final RegExp _dashNumberPattern = RegExp(
  '[\\s_]+-[\\s_]+(\\d{1,4}(?:\\.\\d+)?)(?:v\\d)?$_tokenBoundaryEnd',
  caseSensitive: false,
);
final RegExp _bracketNumberPattern = RegExp(r'\[(\d{1,4})\]');
final RegExp _standaloneNumberPattern = RegExp(
  r'(?<!\d)(\d{1,4}(?:\.\d+)?)(?!\d)',
);

/// Extracts an episode number from a file name without its extension.
///
/// Encoding noise (resolutions, codecs, audio, bracket hashes, and
/// parenthesized years) is removed first. Patterns are tried in priority
/// order: `S01E02`, `E02`/`EP 2`, ` - 02`, `[02]`, and finally the last
/// standalone number (digits not adjacent to other digits, so `episode01`
/// still yields `1`). Returns `null` when no number can be found.
double? parseEpisodeNumber(String nameWithoutExtension) {
  var cleaned = nameWithoutExtension;
  for (final pattern in _noisePatterns) {
    cleaned = cleaned.replaceAll(pattern, ' ');
  }

  final match =
      _seasonEpisodePattern.firstMatch(cleaned) ??
      _episodeMarkerPattern.firstMatch(cleaned) ??
      _dashNumberPattern.firstMatch(cleaned) ??
      _bracketNumberPattern.firstMatch(cleaned) ??
      _lastStandaloneNumber(cleaned);
  if (match == null) {
    return null;
  }
  return double.tryParse(match.group(1)!);
}

RegExpMatch? _lastStandaloneNumber(String input) {
  RegExpMatch? last;
  for (final match in _standaloneNumberPattern.allMatches(input)) {
    last = match;
  }
  return last;
}

final RegExp _extraPattern = RegExp(
  r'(?<![A-Za-z])(?:ncop|nced|creditless|trailer|pv|cm|sample|menu|preview|extras?)(?![A-Za-z])',
  caseSensitive: false,
);

/// Whether a file looks like an extra (creditless opening, trailer, preview,
/// etc.) rather than a regular episode. "Special" is deliberately not treated
/// as an extra.
bool isExtraEpisodeName(String nameWithoutExtension) {
  return _extraPattern.hasMatch(nameWithoutExtension);
}
