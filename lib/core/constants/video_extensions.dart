import 'package:path/path.dart' as p;

/// File extensions counted as video files when scanning an anime folder.
///
/// Kept in one place per PROJECT_SPECIFICATION §6.4. Values are lowercase
/// without the leading dot; matching is case-insensitive.
const Set<String> kVideoExtensions = <String>{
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
};

/// Whether [fileName] ends with one of the supported video extensions.
///
/// Only the final extension is considered (`episode.mkv.backup` does not
/// match). Sibling directories whose names look like video files are never
/// passed here because scanning only inspects `File` entities.
bool isSupportedVideoFileName(String fileName) {
  final extension = p.extension(fileName);
  if (extension.length < 2) {
    return false;
  }
  return kVideoExtensions.contains(extension.substring(1).toLowerCase());
}
