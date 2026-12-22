import 'package:anime_library/core/services/explorer_service.dart';

/// Scriptable [ExplorerService] used by widget tests so no real Windows
/// Explorer process is ever launched.
class FakeExplorerService implements ExplorerService {
  FakeExplorerService({this.result = OpenFolderResult.opened});

  /// Result returned for every call unless [error] is set.
  OpenFolderResult result;

  /// When non-null, [openFolder] throws this instead of returning [result].
  Object? error;

  final List<String> openedPaths = <String>[];
  int callCount = 0;

  @override
  Future<OpenFolderResult> openFolder(String folderPath) async {
    callCount++;
    openedPaths.add(folderPath);
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}

/// Default fake used by widget tests; records calls and reports success.
FakeExplorerService defaultTestExplorerService() => FakeExplorerService();
