import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:win32/win32.dart';

/// Folder and image selection used by the anime form.
///
/// Kept behind an interface so widget tests never open native dialogs.
abstract interface class AnimeFilePicker {
  /// Prompts for an existing folder and returns its path, or `null` when the
  /// user cancels.
  Future<String?> pickDirectory({String? title, String? initialDirectory});

  /// Prompts for a single image file and returns its path, or `null` when the
  /// user cancels.
  Future<String?> pickImageFile({String? title, String? initialDirectory});

  /// Prompts for a single `.zip` backup file and returns its path, or `null`
  /// when the user cancels.
  Future<String?> pickZipFile({String? title, String? initialDirectory});
}

/// Windows folder/image picker backed by the native `IFileOpenDialog` COM
/// interface.
///
/// The dialog runs in a short-lived isolate so the UI thread is not blocked
/// while the modal picker is open.
class WindowsAnimeFilePicker implements AnimeFilePicker {
  const WindowsAnimeFilePicker();

  @override
  Future<String?> pickDirectory({String? title, String? initialDirectory}) {
    final dialogTitle = title ?? 'Select Folder';
    return Isolate.run(
      () => _showOpenDialog(
        selectFolder: true,
        title: dialogTitle,
        initialDirectory: initialDirectory,
      ),
    );
  }

  @override
  Future<String?> pickImageFile({String? title, String? initialDirectory}) {
    final dialogTitle = title ?? 'Select Image';
    return Isolate.run(
      () => _showOpenDialog(
        selectFolder: false,
        title: dialogTitle,
        initialDirectory: initialDirectory,
      ),
    );
  }

  @override
  Future<String?> pickZipFile({String? title, String? initialDirectory}) {
    final dialogTitle = title ?? 'Select Backup';
    return Isolate.run(
      () => _showOpenDialog(
        selectFolder: false,
        title: dialogTitle,
        initialDirectory: initialDirectory,
        filterName: 'Anime Library backups (*.zip)',
        filterSpec: '*.zip',
      ),
    );
  }
}

String? _showOpenDialog({
  required bool selectFolder,
  required String title,
  String? initialDirectory,
  String? filterName,
  String? filterSpec,
}) {
  final hr = CoInitializeEx(COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
  if (hr.isError) {
    throw WindowsException(hr);
  }

  try {
    return using((arena) {
      final dialog = arena.com<IFileOpenDialog>(FileOpenDialog);

      var options =
          dialog.getOptions() |
          FOS_FORCEFILESYSTEM |
          FOS_NOCHANGEDIR |
          FOS_DONTADDTORECENT;
      options = FILEOPENDIALOGOPTIONS(
        selectFolder ? options | FOS_PICKFOLDERS : options | FOS_FILEMUSTEXIST,
      );
      dialog.setOptions(options);
      dialog.setTitle(arena.pcwstr(title));

      if (!selectFolder) {
        final specs = arena<COMDLG_FILTERSPEC>(1);
        specs[0]
          ..pszName = arena.pwstr(
            filterName ?? 'Images (*.jpg,*.jpeg,*.png,*.webp)',
          )
          ..pszSpec = arena.pwstr(filterSpec ?? '*.jpg;*.jpeg;*.png;*.webp');
        dialog.setFileTypes(1, specs);
      }

      final initial = initialDirectory?.trim();
      if (initial != null && initial.isNotEmpty) {
        try {
          final item = arena.adopt(
            SHCreateItemFromParsingName<IShellItem>(
              arena.pcwstr(initial),
              null,
            ),
          );
          dialog.setFolder(item);
        } on WindowsException {
          // An unusable initial folder should not prevent the dialog opening.
        }
      }

      try {
        dialog.show(GetForegroundWindow());
      } on WindowsException catch (error) {
        if (error.hr == HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
          return null;
        }
        rethrow;
      }

      final selectedItem = dialog.getResult();
      if (selectedItem == null) {
        return null;
      }

      final item = arena.adopt(selectedItem);
      final pathPtr = item.getDisplayName(SIGDN_FILESYSPATH);
      try {
        return pathPtr.toDartString();
      } finally {
        CoTaskMemFree(pathPtr);
      }
    });
  } finally {
    CoUninitialize();
  }
}

final animeFilePickerProvider = Provider<AnimeFilePicker>((ref) {
  return const WindowsAnimeFilePicker();
});
