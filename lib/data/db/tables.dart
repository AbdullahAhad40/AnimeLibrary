import 'package:drift/drift.dart';

abstract final class WatchStatusValues {
  static const String none = 'none';
  static const String watching = 'watching';
  static const String completed = 'completed';
  static const String dropped = 'dropped';

  static const List<String> all = [none, watching, completed, dropped];
}

@DataClassName('AnimeRecord')
@TableIndex.sql('CREATE INDEX idx_anime_title ON anime (title COLLATE NOCASE)')
@TableIndex.sql('CREATE INDEX idx_anime_favorite ON anime (is_favorite)')
class AnimeTable extends Table {
  @override
  String get tableName => 'anime';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get folderPath => text()();
  TextColumn get thumbnailPath => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get episodeCurrent => integer().nullable()();
  IntColumn get episodeTotal => integer().nullable()();

  late final Column<String> watchStatus = text()
      .check(watchStatus.isIn(WatchStatusValues.all))
      .withDefault(const Constant(WatchStatusValues.none))();

  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  IntColumn get videoCount => integer().nullable()();
  DateTimeColumn get lastScannedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('Category')
class CategoryTable extends Table {
  @override
  String get tableName => 'category';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get name =>
      text().customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('AnimeCategoryLink')
class AnimeCategoryTable extends Table {
  @override
  String get tableName => 'anime_category';

  IntColumn get animeId =>
      integer().references(AnimeTable, #id, onDelete: KeyAction.cascade)();
  IntColumn get categoryId =>
      integer().references(CategoryTable, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {animeId, categoryId};
}

@DataClassName('HomeTab')
class HomeTabTable extends Table {
  @override
  String get tableName => 'home_tab';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get name =>
      text().customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Whether this is the built-in Default collection (renamable, undeletable).
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
}

@DataClassName('AnimeHomeTabLink')
class AnimeHomeTabTable extends Table {
  @override
  String get tableName => 'anime_home_tab';

  IntColumn get animeId =>
      integer().references(AnimeTable, #id, onDelete: KeyAction.cascade)();
  IntColumn get homeTabId =>
      integer().references(HomeTabTable, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {animeId, homeTabId};
}

@DataClassName('EpisodeRecord')
@TableIndex.sql(
  'CREATE INDEX idx_episode_anime ON episode (anime_id, group_key, sort_index)',
)
@TableIndex.sql(
  'CREATE INDEX idx_episode_last_played ON episode (last_played_at DESC)',
)
class EpisodeTable extends Table {
  @override
  String get tableName => 'episode';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get animeId =>
      integer().references(AnimeTable, #id, onDelete: KeyAction.cascade)();

  /// First-level subfolder name relative to the anime folder, or `''` for
  /// files stored directly in the anime folder (shown as "Main").
  TextColumn get groupKey => text().withDefault(const Constant(''))();

  /// Path relative to the anime folder, always using forward slashes.
  TextColumn get relPath => text()();
  TextColumn get fileName => text()();
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  RealColumn get episodeNumber => real().nullable()();
  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  BoolColumn get isExtra => boolean().withDefault(const Constant(false))();
  IntColumn get durationMs => integer().nullable()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  BoolColumn get isWatched => boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastPlayedAt => dateTime().nullable()();
  BoolColumn get isMissing => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {animeId, relPath},
  ];
}

@DataClassName('EpisodeGroupRecord')
class EpisodeGroupTable extends Table {
  @override
  String get tableName => 'episode_group';

  IntColumn get animeId =>
      integer().references(AnimeTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get groupKey => text()();
  TextColumn get displayName => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Optional season poster stored relative to `userdata/`, e.g.
  /// `thumbnails/12_s_a1b2c3.jpg`. Null means fall back to the main poster.
  TextColumn get thumbnailPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {animeId, groupKey};
}

@DataClassName('SettingEntry')
class SettingTable extends Table {
  @override
  String get tableName => 'setting';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
