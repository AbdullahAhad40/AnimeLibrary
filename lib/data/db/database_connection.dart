import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

/// Opens the Drift database connection on a background isolate.
QueryExecutor openAppDatabaseConnection(File databaseFile) {
  return NativeDatabase.createInBackground(databaseFile);
}
