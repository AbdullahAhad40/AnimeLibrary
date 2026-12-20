import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/storage_paths_provider.dart';
import 'database.dart';
import 'database_connection.dart';

/// The single shared database instance used by the application.
final databaseProvider = Provider<AppDatabase>((ref) {
  final storagePaths = ref.watch(storagePathsProvider);
  final database = AppDatabase(
    openAppDatabaseConnection(File(storagePaths.databaseFilePath)),
  );
  ref.onDispose(() {
    unawaited(database.close());
  });
  return database;
});

/// Creates a database backed by a caller-provided Drift connection.
///
/// Primarily useful for tests that use an in-memory or temporary database.
AppDatabase createAppDatabase(DatabaseConnection connection) {
  return AppDatabase(connection);
}
