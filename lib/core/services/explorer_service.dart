import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../data/services/folder_status_service.dart';

/// Outcome of an attempt to reveal an anime folder in Windows Explorer.
///
/// [missing] is only produced when the shared three-state
/// [WindowsFolderStatusProbe] definitively reported
/// [FolderAvailability.missing]. Disconnected drives, access-denied errors,
/// and every other indeterminate probe result map to [unavailable], which
/// must never be presented as a confirmed missing folder.
enum OpenFolderResult { opened, missing, unavailable, invalidPath, failed }

/// Signature for launching Explorer. Injectable so tests never spawn processes.
typedef ExplorerProcessLauncher = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// Read-only Windows Explorer integration for anime folders.
abstract interface class ExplorerService {
  /// Opens [folderPath] in Windows Explorer without modifying any files.
  Future<OpenFolderResult> openFolder(String folderPath);
}

/// Opens a folder in Windows Explorer after verifying it exists.
///
/// Availability is determined with the shared [WindowsFolderStatusProbe]
/// three-state semantics. The Explorer process is started detached and its
/// exit code is never inspected, because `explorer.exe` commonly exits with
/// code 1 even on success. Original files are never moved, renamed, deleted,
/// or modified.
class WindowsExplorerService implements ExplorerService {
  WindowsExplorerService({
    WindowsFolderStatusProbe? probe,
    ExplorerProcessLauncher? launcher,
  }) : _probe = probe ?? WindowsFolderStatusProbe(),
       _launcher = launcher ?? _defaultLauncher;

  final WindowsFolderStatusProbe _probe;
  final ExplorerProcessLauncher _launcher;

  @override
  Future<OpenFolderResult> openFolder(String folderPath) async {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) {
      return OpenFolderResult.invalidPath;
    }
    if (!p.isAbsolute(trimmed)) {
      return OpenFolderResult.invalidPath;
    }
    final String normalized;
    try {
      normalized = p.normalize(trimmed);
    } catch (_) {
      return OpenFolderResult.invalidPath;
    }

    FolderAvailability availability;
    try {
      availability = _probe.check(normalized);
    } catch (_) {
      availability = FolderAvailability.unknown;
    }
    switch (availability) {
      case FolderAvailability.missing:
        return OpenFolderResult.missing;
      case FolderAvailability.unknown:
        return OpenFolderResult.unavailable;
      case FolderAvailability.exists:
        break;
    }

    try {
      await _launcher('explorer.exe', <String>[normalized]);
      return OpenFolderResult.opened;
    } catch (_) {
      return OpenFolderResult.failed;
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

final explorerServiceProvider = Provider<ExplorerService>((ref) {
  return WindowsExplorerService();
});
