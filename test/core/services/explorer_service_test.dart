import 'dart:io';

import 'package:anime_library/core/services/explorer_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

const int _directoryAttributes = 0x10;
const int _invalidAttributes = 0xFFFFFFFF;

/// Minimal stand-in for a launched Explorer process exposing only exit codes.
class _FakeProcess implements Process {
  _FakeProcess({this.exitCodeValue = 1});

  final int exitCodeValue;

  @override
  Future<int> get exitCode => Future<int>.value(exitCodeValue);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LauncherRecorder {
  _LauncherRecorder({this.process, this.error});

  final Process? process;
  final Object? error;
  final List<(String, List<String>)> calls = <(String, List<String>)>[];

  Future<Process> call(String executable, List<String> arguments) async {
    calls.add((executable, List<String>.of(arguments)));
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return process ?? _FakeProcess();
  }
}

/// A probe that reports every path as an accessible directory and records
/// which paths were inspected.
WindowsFolderStatusProbe _existingProbe({List<String>? seen}) {
  return WindowsFolderStatusProbe(
    readAttributes: (path) {
      seen?.add(path);
      return (attributes: _directoryAttributes, error: 0);
    },
  );
}

/// A probe whose target is not found while its volume root stays reachable,
/// which is the only combination that yields [FolderAvailability.missing].
WindowsFolderStatusProbe _missingProbe(String target) {
  final root = p.rootPrefix(target);
  return WindowsFolderStatusProbe(
    readAttributes: (path) {
      if (path == root) {
        return (attributes: _directoryAttributes, error: 0);
      }
      return (attributes: _invalidAttributes, error: ERROR_FILE_NOT_FOUND);
    },
  );
}

void main() {
  group('WindowsExplorerService', () {
    test(
      'opens an existing folder with the normalized path as one argument',
      () async {
        const rawTarget = r'  C:\Anime Library\日本語 Show  ';
        final expected = p.normalize(rawTarget.trim());
        final launcher = _LauncherRecorder();
        final service = WindowsExplorerService(
          probe: _existingProbe(),
          launcher: launcher.call,
        );

        final result = await service.openFolder(rawTarget);

        expect(result, OpenFolderResult.opened);
        expect(launcher.calls, hasLength(1));
        expect(launcher.calls.single.$1, 'explorer.exe');
        expect(launcher.calls.single.$2, [expected]);
      },
    );

    test(
      'probes the normalized path with the shared three-state probe',
      () async {
        final seen = <String>[];
        final launcher = _LauncherRecorder();
        final service = WindowsExplorerService(
          probe: _existingProbe(seen: seen),
          launcher: launcher.call,
        );

        await service.openFolder(r'  C:\anime\Show\Season 1\..\Season 1  ');

        expect(seen, [p.normalize(r'C:\anime\Show\Season 1')]);
      },
    );

    test('ignores the Explorer exit code and still reports opened', () async {
      final launcher = _LauncherRecorder(
        process: _FakeProcess(exitCodeValue: 1),
      );
      final service = WindowsExplorerService(
        probe: _existingProbe(),
        launcher: launcher.call,
      );

      expect(
        await service.openFolder(r'C:\anime\Show'),
        OpenFolderResult.opened,
      );
      expect(launcher.calls, hasLength(1));
    });

    test(
      'reports missing without launching when the probe is definitive',
      () async {
        const target = r'C:\anime\Missing Show';
        final launcher = _LauncherRecorder();
        final service = WindowsExplorerService(
          probe: _missingProbe(target),
          launcher: launcher.call,
        );

        expect(await service.openFolder(target), OpenFolderResult.missing);
        expect(launcher.calls, isEmpty);
      },
    );

    test(
      'reports unavailable (never missing) for access-denied probes',
      () async {
        final launcher = _LauncherRecorder();
        final service = WindowsExplorerService(
          probe: WindowsFolderStatusProbe(
            readAttributes: (_) =>
                (attributes: _invalidAttributes, error: ERROR_ACCESS_DENIED),
          ),
          launcher: launcher.call,
        );

        expect(
          await service.openFolder(r'C:\anime\Restricted'),
          OpenFolderResult.unavailable,
        );
        expect(launcher.calls, isEmpty);
      },
    );

    test('reports unavailable for a disconnected drive root', () async {
      const target = r'Z:\anime\Show';
      final launcher = _LauncherRecorder();
      final service = WindowsExplorerService(
        probe: WindowsFolderStatusProbe(
          readAttributes: (path) {
            if (path == p.rootPrefix(target)) {
              return (
                attributes: _invalidAttributes,
                error: ERROR_ACCESS_DENIED,
              );
            }
            return (
              attributes: _invalidAttributes,
              error: ERROR_PATH_NOT_FOUND,
            );
          },
        ),
        launcher: launcher.call,
      );

      expect(await service.openFolder(target), OpenFolderResult.unavailable);
      expect(launcher.calls, isEmpty);
    });

    test('maps probe exceptions to unavailable without launching', () async {
      final launcher = _LauncherRecorder();
      final service = WindowsExplorerService(
        probe: WindowsFolderStatusProbe(
          readAttributes: (_) => throw StateError('probe exploded'),
        ),
        launcher: launcher.call,
      );

      expect(
        await service.openFolder(r'C:\anime\Show'),
        OpenFolderResult.unavailable,
      );
      expect(launcher.calls, isEmpty);
    });

    test(
      'rejects empty and relative paths before probing or launching',
      () async {
        final seen = <String>[];
        final launcher = _LauncherRecorder();
        final service = WindowsExplorerService(
          probe: _existingProbe(seen: seen),
          launcher: launcher.call,
        );

        expect(await service.openFolder(''), OpenFolderResult.invalidPath);
        expect(await service.openFolder('   '), OpenFolderResult.invalidPath);
        expect(
          await service.openFolder(r'relative\folder'),
          OpenFolderResult.invalidPath,
        );
        expect(seen, isEmpty);
        expect(launcher.calls, isEmpty);
      },
    );

    test('reports failed when launching Explorer throws', () async {
      final launcher = _LauncherRecorder(
        error: ProcessException('explorer.exe', const [], 'launch failed'),
      );
      final service = WindowsExplorerService(
        probe: _existingProbe(),
        launcher: launcher.call,
      );

      expect(
        await service.openFolder(r'C:\anime\Show'),
        OpenFolderResult.failed,
      );
      expect(launcher.calls, hasLength(1));
    });
  });

  test('explorerServiceProvider provides a WindowsExplorerService', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(explorerServiceProvider),
      isA<WindowsExplorerService>(),
    );
  });
}
