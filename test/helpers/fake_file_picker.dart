import 'package:anime_library/core/services/file_picker_service.dart';

/// Scriptable picker used by widget tests so native dialogs never open.
class FakeAnimeFilePicker implements AnimeFilePicker {
  final List<String?> directoryResults = [];
  final List<String?> imageResults = [];
  final List<String?> zipResults = [];
  Object? directoryError;
  Object? imageError;
  Object? zipError;
  String? lastDirectoryInitial;
  String? lastImageInitial;
  String? lastZipInitial;
  int directoryCallCount = 0;
  int imageCallCount = 0;
  int zipCallCount = 0;

  @override
  Future<String?> pickDirectory({
    String? title,
    String? initialDirectory,
  }) async {
    directoryCallCount++;
    lastDirectoryInitial = initialDirectory;
    if (directoryError != null) {
      throw directoryError!;
    }
    if (directoryResults.isEmpty) {
      return null;
    }
    return directoryResults.removeAt(0);
  }

  @override
  Future<String?> pickImageFile({
    String? title,
    String? initialDirectory,
  }) async {
    imageCallCount++;
    lastImageInitial = initialDirectory;
    if (imageError != null) {
      throw imageError!;
    }
    if (imageResults.isEmpty) {
      return null;
    }
    return imageResults.removeAt(0);
  }

  @override
  Future<String?> pickZipFile({String? title, String? initialDirectory}) async {
    zipCallCount++;
    lastZipInitial = initialDirectory;
    if (zipError != null) {
      throw zipError!;
    }
    if (zipResults.isEmpty) {
      return null;
    }
    return zipResults.removeAt(0);
  }
}
