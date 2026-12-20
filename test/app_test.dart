import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/core/storage/storage_paths_provider.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'helpers/pump_test_app.dart';

void main() {
  testWidgets('application starts with the navigation shell', (tester) async {
    await pumpTestApp(tester);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Anime Library');
    expect(app.debugShowCheckedModeBanner, isFalse);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('No favourites yet'), findsOneWidget);
  });

  testWidgets('shows a readable error when storage cannot be prepared', (
    tester,
  ) async {
    const message = 'Explicit data folder is not writable.';
    await pumpTestApp(
      tester,
      storagePathsOverride: storagePathsProvider.overrideWith(
        (ref) => throw const StorageException(message),
      ),
    );

    expect(find.text('Anime Library could not start'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('shows a readable error when the database cannot be opened', (
    tester,
  ) async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'anime_library_bootstrap_failure_test_',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    final invalidDatabasePath = p.join(tempDirectory.path, 'library.sqlite');
    Directory(invalidDatabasePath).createSync();
    final unavailableDatabase = createAppDatabase(
      DatabaseConnection(
        NativeDatabase(File(invalidDatabasePath)),
        closeStreamsSynchronously: true,
      ),
    );

    await pumpTestApp(tester, database: unavailableDatabase);

    expect(find.text('Anime Library could not start'), findsOneWidget);
    expect(
      find.textContaining('could not open its local data folder'),
      findsOneWidget,
    );
    expect(find.byType(NavigationRail), findsNothing);
  });
}
