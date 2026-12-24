import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Signature for launching a helper process. Injectable for tests.
typedef FileProcessLauncher = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// Opens individual episode files outside the app without modifying them.
abstract interface class FileOpenService {
  /// Opens [filePath] with the user's default associated program.
  Future<bool> openWithDefaultPlayer(String filePath);

  /// Opens Windows Explorer with [filePath] selected.
  Future<bool> showInExplorer(String filePath);
}

/// Production implementation backed by `explorer.exe`.
///
/// `explorer.exe` exits with code 1 even on success, so only a launch
/// failure is reported as `false`. Original files are never touched.
class WindowsFileOpenService implements FileOpenService {
  WindowsFileOpenService({FileProcessLauncher? launcher})
    : _launcher = launcher ?? _defaultLauncher;

  final FileProcessLauncher _launcher;

  @override
  Future<bool> openWithDefaultPlayer(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    try {
      await _launcher('explorer.exe', <String>[trimmed]);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> showInExplorer(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    try {
      await _launcher('explorer.exe', <String>['/select,', trimmed]);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Process> _defaultLauncher(
    String executable,
    List<String> arguments,
  ) {
    return Process.start(
      executable,
      arguments,
      mode: ProcessStartMode.detached,
    );
  }
}

final fileOpenServiceProvider = Provider<FileOpenService>((ref) {
  return WindowsFileOpenService();
});
