import 'package:anime_library/core/services/file_picker_service.dart';

/// Scriptable picker used by widget tests so native dialogs never open.
class FakeAnimeFilePicker implements AnimeFilePicker {
  final List<String?> directoryResults = [];
  final List<String?> imageResults = [];
  Object? directoryError;
  Object? imageError;
  String? lastDirectoryInitial;
  String? lastImageInitial;
  int directoryCallCount = 0;
  int imageCallCount = 0;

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
}
