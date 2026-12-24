import 'package:anime_library/core/services/file_open_service.dart';

/// Records external file actions without launching any process.
class FakeFileOpenService implements FileOpenService {
  final List<String> openedWithDefaultPlayer = <String>[];
  final List<String> shownInExplorer = <String>[];
  bool result = true;

  @override
  Future<bool> openWithDefaultPlayer(String filePath) async {
    openedWithDefaultPlayer.add(filePath);
    return result;
  }

  @override
  Future<bool> showInExplorer(String filePath) async {
    shownInExplorer.add(filePath);
    return result;
  }
}
