// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $AnimeTableTable extends AnimeTable
    with TableInfo<$AnimeTableTable, AnimeRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnimeTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _folderPathMeta = const VerificationMeta(
    'folderPath',
  );
  @override
  late final GeneratedColumn<String> folderPath = GeneratedColumn<String>(
    'folder_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailPathMeta = const VerificationMeta(
    'thumbnailPath',
  );
  @override
  late final GeneratedColumn<String> thumbnailPath = GeneratedColumn<String>(
    'thumbnail_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _episodeCurrentMeta = const VerificationMeta(
    'episodeCurrent',
  );
  @override
  late final GeneratedColumn<int> episodeCurrent = GeneratedColumn<int>(
    'episode_current',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _episodeTotalMeta = const VerificationMeta(
    'episodeTotal',
  );
  @override
  late final GeneratedColumn<int> episodeTotal = GeneratedColumn<int>(
    'episode_total',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _watchStatusMeta = const VerificationMeta(
    'watchStatus',
  );
  @override
  late final GeneratedColumn<String> watchStatus = GeneratedColumn<String>(
    'watch_status',
    aliasedName,
    false,
    check: () => watchStatus.isIn(WatchStatusValues.all),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(WatchStatusValues.none),
  );
  static const VerificationMeta _isFavoriteMeta = const VerificationMeta(
    'isFavorite',
  );
  @override
  late final GeneratedColumn<bool> isFavorite = GeneratedColumn<bool>(
    'is_favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _videoCountMeta = const VerificationMeta(
    'videoCount',
  );
  @override
  late final GeneratedColumn<int> videoCount = GeneratedColumn<int>(
    'video_count',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScannedAtMeta = const VerificationMeta(
    'lastScannedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastScannedAt =
      GeneratedColumn<DateTime>(
        'last_scanned_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    folderPath,
    thumbnailPath,
    description,
    episodeCurrent,
    episodeTotal,
    watchStatus,
    isFavorite,
    videoCount,
    lastScannedAt,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'anime';
  @override
  VerificationContext validateIntegrity(
    Insertable<AnimeRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('folder_path')) {
      context.handle(
        _folderPathMeta,
        folderPath.isAcceptableOrUnknown(data['folder_path']!, _folderPathMeta),
      );
    } else if (isInserting) {
      context.missing(_folderPathMeta);
    }
    if (data.containsKey('thumbnail_path')) {
      context.handle(
        _thumbnailPathMeta,
        thumbnailPath.isAcceptableOrUnknown(
          data['thumbnail_path']!,
          _thumbnailPathMeta,
        ),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('episode_current')) {
      context.handle(
        _episodeCurrentMeta,
        episodeCurrent.isAcceptableOrUnknown(
          data['episode_current']!,
          _episodeCurrentMeta,
        ),
      );
    }
    if (data.containsKey('episode_total')) {
      context.handle(
        _episodeTotalMeta,
        episodeTotal.isAcceptableOrUnknown(
          data['episode_total']!,
          _episodeTotalMeta,
        ),
      );
    }
    if (data.containsKey('watch_status')) {
      context.handle(
        _watchStatusMeta,
        watchStatus.isAcceptableOrUnknown(
          data['watch_status']!,
          _watchStatusMeta,
        ),
      );
    }
    if (data.containsKey('is_favorite')) {
      context.handle(
        _isFavoriteMeta,
        isFavorite.isAcceptableOrUnknown(data['is_favorite']!, _isFavoriteMeta),
      );
    }
    if (data.containsKey('video_count')) {
      context.handle(
        _videoCountMeta,
        videoCount.isAcceptableOrUnknown(data['video_count']!, _videoCountMeta),
      );
    }
    if (data.containsKey('last_scanned_at')) {
      context.handle(
        _lastScannedAtMeta,
        lastScannedAt.isAcceptableOrUnknown(
          data['last_scanned_at']!,
          _lastScannedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AnimeRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AnimeRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      folderPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folder_path'],
      )!,
      thumbnailPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_path'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      episodeCurrent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}episode_current'],
      ),
      episodeTotal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}episode_total'],
      ),
      watchStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}watch_status'],
      )!,
      isFavorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_favorite'],
      )!,
      videoCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}video_count'],
      ),
      lastScannedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_scanned_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AnimeTableTable createAlias(String alias) {
    return $AnimeTableTable(attachedDatabase, alias);
  }
}

class AnimeRecord extends DataClass implements Insertable<AnimeRecord> {
  final int id;
  final String title;
  final String folderPath;
  final String? thumbnailPath;
  final String? description;
  final int? episodeCurrent;
  final int? episodeTotal;
  final String watchStatus;
  final bool isFavorite;
  final int? videoCount;
  final DateTime? lastScannedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  const AnimeRecord({
    required this.id,
    required this.title,
    required this.folderPath,
    this.thumbnailPath,
    this.description,
    this.episodeCurrent,
    this.episodeTotal,
    required this.watchStatus,
    required this.isFavorite,
    this.videoCount,
    this.lastScannedAt,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['folder_path'] = Variable<String>(folderPath);
    if (!nullToAbsent || thumbnailPath != null) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath);
    }
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || episodeCurrent != null) {
      map['episode_current'] = Variable<int>(episodeCurrent);
    }
    if (!nullToAbsent || episodeTotal != null) {
      map['episode_total'] = Variable<int>(episodeTotal);
    }
    map['watch_status'] = Variable<String>(watchStatus);
    map['is_favorite'] = Variable<bool>(isFavorite);
    if (!nullToAbsent || videoCount != null) {
      map['video_count'] = Variable<int>(videoCount);
    }
    if (!nullToAbsent || lastScannedAt != null) {
      map['last_scanned_at'] = Variable<DateTime>(lastScannedAt);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  AnimeTableCompanion toCompanion(bool nullToAbsent) {
    return AnimeTableCompanion(
      id: Value(id),
      title: Value(title),
      folderPath: Value(folderPath),
      thumbnailPath: thumbnailPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailPath),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      episodeCurrent: episodeCurrent == null && nullToAbsent
          ? const Value.absent()
          : Value(episodeCurrent),
      episodeTotal: episodeTotal == null && nullToAbsent
          ? const Value.absent()
          : Value(episodeTotal),
      watchStatus: Value(watchStatus),
      isFavorite: Value(isFavorite),
      videoCount: videoCount == null && nullToAbsent
          ? const Value.absent()
          : Value(videoCount),
      lastScannedAt: lastScannedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScannedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory AnimeRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AnimeRecord(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      folderPath: serializer.fromJson<String>(json['folderPath']),
      thumbnailPath: serializer.fromJson<String?>(json['thumbnailPath']),
      description: serializer.fromJson<String?>(json['description']),
      episodeCurrent: serializer.fromJson<int?>(json['episodeCurrent']),
      episodeTotal: serializer.fromJson<int?>(json['episodeTotal']),
      watchStatus: serializer.fromJson<String>(json['watchStatus']),
      isFavorite: serializer.fromJson<bool>(json['isFavorite']),
      videoCount: serializer.fromJson<int?>(json['videoCount']),
      lastScannedAt: serializer.fromJson<DateTime?>(json['lastScannedAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'folderPath': serializer.toJson<String>(folderPath),
      'thumbnailPath': serializer.toJson<String?>(thumbnailPath),
      'description': serializer.toJson<String?>(description),
      'episodeCurrent': serializer.toJson<int?>(episodeCurrent),
      'episodeTotal': serializer.toJson<int?>(episodeTotal),
      'watchStatus': serializer.toJson<String>(watchStatus),
      'isFavorite': serializer.toJson<bool>(isFavorite),
      'videoCount': serializer.toJson<int?>(videoCount),
      'lastScannedAt': serializer.toJson<DateTime?>(lastScannedAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AnimeRecord copyWith({
    int? id,
    String? title,
    String? folderPath,
    Value<String?> thumbnailPath = const Value.absent(),
    Value<String?> description = const Value.absent(),
    Value<int?> episodeCurrent = const Value.absent(),
    Value<int?> episodeTotal = const Value.absent(),
    String? watchStatus,
    bool? isFavorite,
    Value<int?> videoCount = const Value.absent(),
    Value<DateTime?> lastScannedAt = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => AnimeRecord(
    id: id ?? this.id,
    title: title ?? this.title,
    folderPath: folderPath ?? this.folderPath,
    thumbnailPath: thumbnailPath.present
        ? thumbnailPath.value
        : this.thumbnailPath,
    description: description.present ? description.value : this.description,
    episodeCurrent: episodeCurrent.present
        ? episodeCurrent.value
        : this.episodeCurrent,
    episodeTotal: episodeTotal.present ? episodeTotal.value : this.episodeTotal,
    watchStatus: watchStatus ?? this.watchStatus,
    isFavorite: isFavorite ?? this.isFavorite,
    videoCount: videoCount.present ? videoCount.value : this.videoCount,
    lastScannedAt: lastScannedAt.present
        ? lastScannedAt.value
        : this.lastScannedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AnimeRecord copyWithCompanion(AnimeTableCompanion data) {
    return AnimeRecord(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      folderPath: data.folderPath.present
          ? data.folderPath.value
          : this.folderPath,
      thumbnailPath: data.thumbnailPath.present
          ? data.thumbnailPath.value
          : this.thumbnailPath,
      description: data.description.present
          ? data.description.value
          : this.description,
      episodeCurrent: data.episodeCurrent.present
          ? data.episodeCurrent.value
          : this.episodeCurrent,
      episodeTotal: data.episodeTotal.present
          ? data.episodeTotal.value
          : this.episodeTotal,
      watchStatus: data.watchStatus.present
          ? data.watchStatus.value
          : this.watchStatus,
      isFavorite: data.isFavorite.present
          ? data.isFavorite.value
          : this.isFavorite,
      videoCount: data.videoCount.present
          ? data.videoCount.value
          : this.videoCount,
      lastScannedAt: data.lastScannedAt.present
          ? data.lastScannedAt.value
          : this.lastScannedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AnimeRecord(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('folderPath: $folderPath, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('description: $description, ')
          ..write('episodeCurrent: $episodeCurrent, ')
          ..write('episodeTotal: $episodeTotal, ')
          ..write('watchStatus: $watchStatus, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('videoCount: $videoCount, ')
          ..write('lastScannedAt: $lastScannedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    folderPath,
    thumbnailPath,
    description,
    episodeCurrent,
    episodeTotal,
    watchStatus,
    isFavorite,
    videoCount,
    lastScannedAt,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnimeRecord &&
          other.id == this.id &&
          other.title == this.title &&
          other.folderPath == this.folderPath &&
          other.thumbnailPath == this.thumbnailPath &&
          other.description == this.description &&
          other.episodeCurrent == this.episodeCurrent &&
          other.episodeTotal == this.episodeTotal &&
          other.watchStatus == this.watchStatus &&
          other.isFavorite == this.isFavorite &&
          other.videoCount == this.videoCount &&
          other.lastScannedAt == this.lastScannedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class AnimeTableCompanion extends UpdateCompanion<AnimeRecord> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> folderPath;
  final Value<String?> thumbnailPath;
  final Value<String?> description;
  final Value<int?> episodeCurrent;
  final Value<int?> episodeTotal;
  final Value<String> watchStatus;
  final Value<bool> isFavorite;
  final Value<int?> videoCount;
  final Value<DateTime?> lastScannedAt;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const AnimeTableCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.folderPath = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.description = const Value.absent(),
    this.episodeCurrent = const Value.absent(),
    this.episodeTotal = const Value.absent(),
    this.watchStatus = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.videoCount = const Value.absent(),
    this.lastScannedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  AnimeTableCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    required String folderPath,
    this.thumbnailPath = const Value.absent(),
    this.description = const Value.absent(),
    this.episodeCurrent = const Value.absent(),
    this.episodeTotal = const Value.absent(),
    this.watchStatus = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.videoCount = const Value.absent(),
    this.lastScannedAt = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : title = Value(title),
       folderPath = Value(folderPath),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AnimeRecord> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? folderPath,
    Expression<String>? thumbnailPath,
    Expression<String>? description,
    Expression<int>? episodeCurrent,
    Expression<int>? episodeTotal,
    Expression<String>? watchStatus,
    Expression<bool>? isFavorite,
    Expression<int>? videoCount,
    Expression<DateTime>? lastScannedAt,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (folderPath != null) 'folder_path': folderPath,
      if (thumbnailPath != null) 'thumbnail_path': thumbnailPath,
      if (description != null) 'description': description,
      if (episodeCurrent != null) 'episode_current': episodeCurrent,
      if (episodeTotal != null) 'episode_total': episodeTotal,
      if (watchStatus != null) 'watch_status': watchStatus,
      if (isFavorite != null) 'is_favorite': isFavorite,
      if (videoCount != null) 'video_count': videoCount,
      if (lastScannedAt != null) 'last_scanned_at': lastScannedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  AnimeTableCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String>? folderPath,
    Value<String?>? thumbnailPath,
    Value<String?>? description,
    Value<int?>? episodeCurrent,
    Value<int?>? episodeTotal,
    Value<String>? watchStatus,
    Value<bool>? isFavorite,
    Value<int?>? videoCount,
    Value<DateTime?>? lastScannedAt,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return AnimeTableCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      folderPath: folderPath ?? this.folderPath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      description: description ?? this.description,
      episodeCurrent: episodeCurrent ?? this.episodeCurrent,
      episodeTotal: episodeTotal ?? this.episodeTotal,
      watchStatus: watchStatus ?? this.watchStatus,
      isFavorite: isFavorite ?? this.isFavorite,
      videoCount: videoCount ?? this.videoCount,
      lastScannedAt: lastScannedAt ?? this.lastScannedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (folderPath.present) {
      map['folder_path'] = Variable<String>(folderPath.value);
    }
    if (thumbnailPath.present) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (episodeCurrent.present) {
      map['episode_current'] = Variable<int>(episodeCurrent.value);
    }
    if (episodeTotal.present) {
      map['episode_total'] = Variable<int>(episodeTotal.value);
    }
    if (watchStatus.present) {
      map['watch_status'] = Variable<String>(watchStatus.value);
    }
    if (isFavorite.present) {
      map['is_favorite'] = Variable<bool>(isFavorite.value);
    }
    if (videoCount.present) {
      map['video_count'] = Variable<int>(videoCount.value);
    }
    if (lastScannedAt.present) {
      map['last_scanned_at'] = Variable<DateTime>(lastScannedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnimeTableCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('folderPath: $folderPath, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('description: $description, ')
          ..write('episodeCurrent: $episodeCurrent, ')
          ..write('episodeTotal: $episodeTotal, ')
          ..write('watchStatus: $watchStatus, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('videoCount: $videoCount, ')
          ..write('lastScannedAt: $lastScannedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $CategoryTableTable extends CategoryTable
    with TableInfo<$CategoryTableTable, Category> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoryTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE COLLATE NOCASE',
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'category';
  @override
  VerificationContext validateIntegrity(
    Insertable<Category> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Category map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Category(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $CategoryTableTable createAlias(String alias) {
    return $CategoryTableTable(attachedDatabase, alias);
  }
}

class Category extends DataClass implements Insertable<Category> {
  final int id;
  final String name;
  final int sortOrder;
  const Category({
    required this.id,
    required this.name,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  CategoryTableCompanion toCompanion(bool nullToAbsent) {
    return CategoryTableCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
    );
  }

  factory Category.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Category(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  Category copyWith({int? id, String? name, int? sortOrder}) => Category(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  Category copyWithCompanion(CategoryTableCompanion data) {
    return Category(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Category(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Category &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder);
}

class CategoryTableCompanion extends UpdateCompanion<Category> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> sortOrder;
  const CategoryTableCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  CategoryTableCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.sortOrder = const Value.absent(),
  }) : name = Value(name);
  static Insertable<Category> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  CategoryTableCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? sortOrder,
  }) {
    return CategoryTableCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoryTableCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $AnimeCategoryTableTable extends AnimeCategoryTable
    with TableInfo<$AnimeCategoryTableTable, AnimeCategoryLink> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnimeCategoryTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _animeIdMeta = const VerificationMeta(
    'animeId',
  );
  @override
  late final GeneratedColumn<int> animeId = GeneratedColumn<int>(
    'anime_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES anime (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES category (id) ON DELETE CASCADE',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [animeId, categoryId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'anime_category';
  @override
  VerificationContext validateIntegrity(
    Insertable<AnimeCategoryLink> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('anime_id')) {
      context.handle(
        _animeIdMeta,
        animeId.isAcceptableOrUnknown(data['anime_id']!, _animeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_animeIdMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {animeId, categoryId};
  @override
  AnimeCategoryLink map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AnimeCategoryLink(
      animeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}anime_id'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}category_id'],
      )!,
    );
  }

  @override
  $AnimeCategoryTableTable createAlias(String alias) {
    return $AnimeCategoryTableTable(attachedDatabase, alias);
  }
}

class AnimeCategoryLink extends DataClass
    implements Insertable<AnimeCategoryLink> {
  final int animeId;
  final int categoryId;
  const AnimeCategoryLink({required this.animeId, required this.categoryId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['anime_id'] = Variable<int>(animeId);
    map['category_id'] = Variable<int>(categoryId);
    return map;
  }

  AnimeCategoryTableCompanion toCompanion(bool nullToAbsent) {
    return AnimeCategoryTableCompanion(
      animeId: Value(animeId),
      categoryId: Value(categoryId),
    );
  }

  factory AnimeCategoryLink.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AnimeCategoryLink(
      animeId: serializer.fromJson<int>(json['animeId']),
      categoryId: serializer.fromJson<int>(json['categoryId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'animeId': serializer.toJson<int>(animeId),
      'categoryId': serializer.toJson<int>(categoryId),
    };
  }

  AnimeCategoryLink copyWith({int? animeId, int? categoryId}) =>
      AnimeCategoryLink(
        animeId: animeId ?? this.animeId,
        categoryId: categoryId ?? this.categoryId,
      );
  AnimeCategoryLink copyWithCompanion(AnimeCategoryTableCompanion data) {
    return AnimeCategoryLink(
      animeId: data.animeId.present ? data.animeId.value : this.animeId,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AnimeCategoryLink(')
          ..write('animeId: $animeId, ')
          ..write('categoryId: $categoryId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(animeId, categoryId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnimeCategoryLink &&
          other.animeId == this.animeId &&
          other.categoryId == this.categoryId);
}

class AnimeCategoryTableCompanion extends UpdateCompanion<AnimeCategoryLink> {
  final Value<int> animeId;
  final Value<int> categoryId;
  final Value<int> rowid;
  const AnimeCategoryTableCompanion({
    this.animeId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AnimeCategoryTableCompanion.insert({
    required int animeId,
    required int categoryId,
    this.rowid = const Value.absent(),
  }) : animeId = Value(animeId),
       categoryId = Value(categoryId);
  static Insertable<AnimeCategoryLink> custom({
    Expression<int>? animeId,
    Expression<int>? categoryId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (animeId != null) 'anime_id': animeId,
      if (categoryId != null) 'category_id': categoryId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AnimeCategoryTableCompanion copyWith({
    Value<int>? animeId,
    Value<int>? categoryId,
    Value<int>? rowid,
  }) {
    return AnimeCategoryTableCompanion(
      animeId: animeId ?? this.animeId,
      categoryId: categoryId ?? this.categoryId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (animeId.present) {
      map['anime_id'] = Variable<int>(animeId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnimeCategoryTableCompanion(')
          ..write('animeId: $animeId, ')
          ..write('categoryId: $categoryId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HomeTabTableTable extends HomeTabTable
    with TableInfo<$HomeTabTableTable, HomeTab> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HomeTabTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE COLLATE NOCASE',
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isDefaultMeta = const VerificationMeta(
    'isDefault',
  );
  @override
  late final GeneratedColumn<bool> isDefault = GeneratedColumn<bool>(
    'is_default',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_default" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, sortOrder, isDefault];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'home_tab';
  @override
  VerificationContext validateIntegrity(
    Insertable<HomeTab> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_default')) {
      context.handle(
        _isDefaultMeta,
        isDefault.isAcceptableOrUnknown(data['is_default']!, _isDefaultMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HomeTab map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HomeTab(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isDefault: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_default'],
      )!,
    );
  }

  @override
  $HomeTabTableTable createAlias(String alias) {
    return $HomeTabTableTable(attachedDatabase, alias);
  }
}

class HomeTab extends DataClass implements Insertable<HomeTab> {
  final int id;
  final String name;
  final int sortOrder;

  /// Whether this is the built-in Default collection (renamable, undeletable).
  final bool isDefault;
  const HomeTab({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.isDefault,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_default'] = Variable<bool>(isDefault);
    return map;
  }

  HomeTabTableCompanion toCompanion(bool nullToAbsent) {
    return HomeTabTableCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      isDefault: Value(isDefault),
    );
  }

  factory HomeTab.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HomeTab(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      isDefault: serializer.fromJson<bool>(json['isDefault']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'isDefault': serializer.toJson<bool>(isDefault),
    };
  }

  HomeTab copyWith({int? id, String? name, int? sortOrder, bool? isDefault}) =>
      HomeTab(
        id: id ?? this.id,
        name: name ?? this.name,
        sortOrder: sortOrder ?? this.sortOrder,
        isDefault: isDefault ?? this.isDefault,
      );
  HomeTab copyWithCompanion(HomeTabTableCompanion data) {
    return HomeTab(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isDefault: data.isDefault.present ? data.isDefault.value : this.isDefault,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HomeTab(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isDefault: $isDefault')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, sortOrder, isDefault);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HomeTab &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.isDefault == this.isDefault);
}

class HomeTabTableCompanion extends UpdateCompanion<HomeTab> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<bool> isDefault;
  const HomeTabTableCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isDefault = const Value.absent(),
  });
  HomeTabTableCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.sortOrder = const Value.absent(),
    this.isDefault = const Value.absent(),
  }) : name = Value(name);
  static Insertable<HomeTab> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<bool>? isDefault,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isDefault != null) 'is_default': isDefault,
    });
  }

  HomeTabTableCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<bool>? isDefault,
  }) {
    return HomeTabTableCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isDefault.present) {
      map['is_default'] = Variable<bool>(isDefault.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HomeTabTableCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isDefault: $isDefault')
          ..write(')'))
        .toString();
  }
}

class $AnimeHomeTabTableTable extends AnimeHomeTabTable
    with TableInfo<$AnimeHomeTabTableTable, AnimeHomeTabLink> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnimeHomeTabTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _animeIdMeta = const VerificationMeta(
    'animeId',
  );
  @override
  late final GeneratedColumn<int> animeId = GeneratedColumn<int>(
    'anime_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES anime (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _homeTabIdMeta = const VerificationMeta(
    'homeTabId',
  );
  @override
  late final GeneratedColumn<int> homeTabId = GeneratedColumn<int>(
    'home_tab_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES home_tab (id) ON DELETE CASCADE',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [animeId, homeTabId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'anime_home_tab';
  @override
  VerificationContext validateIntegrity(
    Insertable<AnimeHomeTabLink> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('anime_id')) {
      context.handle(
        _animeIdMeta,
        animeId.isAcceptableOrUnknown(data['anime_id']!, _animeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_animeIdMeta);
    }
    if (data.containsKey('home_tab_id')) {
      context.handle(
        _homeTabIdMeta,
        homeTabId.isAcceptableOrUnknown(data['home_tab_id']!, _homeTabIdMeta),
      );
    } else if (isInserting) {
      context.missing(_homeTabIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {animeId, homeTabId};
  @override
  AnimeHomeTabLink map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AnimeHomeTabLink(
      animeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}anime_id'],
      )!,
      homeTabId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}home_tab_id'],
      )!,
    );
  }

  @override
  $AnimeHomeTabTableTable createAlias(String alias) {
    return $AnimeHomeTabTableTable(attachedDatabase, alias);
  }
}

class AnimeHomeTabLink extends DataClass
    implements Insertable<AnimeHomeTabLink> {
  final int animeId;
  final int homeTabId;
  const AnimeHomeTabLink({required this.animeId, required this.homeTabId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['anime_id'] = Variable<int>(animeId);
    map['home_tab_id'] = Variable<int>(homeTabId);
    return map;
  }

  AnimeHomeTabTableCompanion toCompanion(bool nullToAbsent) {
    return AnimeHomeTabTableCompanion(
      animeId: Value(animeId),
      homeTabId: Value(homeTabId),
    );
  }

  factory AnimeHomeTabLink.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AnimeHomeTabLink(
      animeId: serializer.fromJson<int>(json['animeId']),
      homeTabId: serializer.fromJson<int>(json['homeTabId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'animeId': serializer.toJson<int>(animeId),
      'homeTabId': serializer.toJson<int>(homeTabId),
    };
  }

  AnimeHomeTabLink copyWith({int? animeId, int? homeTabId}) => AnimeHomeTabLink(
    animeId: animeId ?? this.animeId,
    homeTabId: homeTabId ?? this.homeTabId,
  );
  AnimeHomeTabLink copyWithCompanion(AnimeHomeTabTableCompanion data) {
    return AnimeHomeTabLink(
      animeId: data.animeId.present ? data.animeId.value : this.animeId,
      homeTabId: data.homeTabId.present ? data.homeTabId.value : this.homeTabId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AnimeHomeTabLink(')
          ..write('animeId: $animeId, ')
          ..write('homeTabId: $homeTabId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(animeId, homeTabId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnimeHomeTabLink &&
          other.animeId == this.animeId &&
          other.homeTabId == this.homeTabId);
}

class AnimeHomeTabTableCompanion extends UpdateCompanion<AnimeHomeTabLink> {
  final Value<int> animeId;
  final Value<int> homeTabId;
  final Value<int> rowid;
  const AnimeHomeTabTableCompanion({
    this.animeId = const Value.absent(),
    this.homeTabId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AnimeHomeTabTableCompanion.insert({
    required int animeId,
    required int homeTabId,
    this.rowid = const Value.absent(),
  }) : animeId = Value(animeId),
       homeTabId = Value(homeTabId);
  static Insertable<AnimeHomeTabLink> custom({
    Expression<int>? animeId,
    Expression<int>? homeTabId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (animeId != null) 'anime_id': animeId,
      if (homeTabId != null) 'home_tab_id': homeTabId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AnimeHomeTabTableCompanion copyWith({
    Value<int>? animeId,
    Value<int>? homeTabId,
    Value<int>? rowid,
  }) {
    return AnimeHomeTabTableCompanion(
      animeId: animeId ?? this.animeId,
      homeTabId: homeTabId ?? this.homeTabId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (animeId.present) {
      map['anime_id'] = Variable<int>(animeId.value);
    }
    if (homeTabId.present) {
      map['home_tab_id'] = Variable<int>(homeTabId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnimeHomeTabTableCompanion(')
          ..write('animeId: $animeId, ')
          ..write('homeTabId: $homeTabId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EpisodeTableTable extends EpisodeTable
    with TableInfo<$EpisodeTableTable, EpisodeRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EpisodeTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _animeIdMeta = const VerificationMeta(
    'animeId',
  );
  @override
  late final GeneratedColumn<int> animeId = GeneratedColumn<int>(
    'anime_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES anime (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _groupKeyMeta = const VerificationMeta(
    'groupKey',
  );
  @override
  late final GeneratedColumn<String> groupKey = GeneratedColumn<String>(
    'group_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _relPathMeta = const VerificationMeta(
    'relPath',
  );
  @override
  late final GeneratedColumn<String> relPath = GeneratedColumn<String>(
    'rel_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileSizeMeta = const VerificationMeta(
    'fileSize',
  );
  @override
  late final GeneratedColumn<int> fileSize = GeneratedColumn<int>(
    'file_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _episodeNumberMeta = const VerificationMeta(
    'episodeNumber',
  );
  @override
  late final GeneratedColumn<double> episodeNumber = GeneratedColumn<double>(
    'episode_number',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortIndexMeta = const VerificationMeta(
    'sortIndex',
  );
  @override
  late final GeneratedColumn<int> sortIndex = GeneratedColumn<int>(
    'sort_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isExtraMeta = const VerificationMeta(
    'isExtra',
  );
  @override
  late final GeneratedColumn<bool> isExtra = GeneratedColumn<bool>(
    'is_extra',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_extra" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMsMeta = const VerificationMeta(
    'positionMs',
  );
  @override
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isWatchedMeta = const VerificationMeta(
    'isWatched',
  );
  @override
  late final GeneratedColumn<bool> isWatched = GeneratedColumn<bool>(
    'is_watched',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_watched" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastPlayedAtMeta = const VerificationMeta(
    'lastPlayedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastPlayedAt = GeneratedColumn<DateTime>(
    'last_played_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isMissingMeta = const VerificationMeta(
    'isMissing',
  );
  @override
  late final GeneratedColumn<bool> isMissing = GeneratedColumn<bool>(
    'is_missing',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_missing" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    animeId,
    groupKey,
    relPath,
    fileName,
    fileSize,
    episodeNumber,
    sortIndex,
    isExtra,
    durationMs,
    positionMs,
    isWatched,
    lastPlayedAt,
    isMissing,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'episode';
  @override
  VerificationContext validateIntegrity(
    Insertable<EpisodeRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('anime_id')) {
      context.handle(
        _animeIdMeta,
        animeId.isAcceptableOrUnknown(data['anime_id']!, _animeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_animeIdMeta);
    }
    if (data.containsKey('group_key')) {
      context.handle(
        _groupKeyMeta,
        groupKey.isAcceptableOrUnknown(data['group_key']!, _groupKeyMeta),
      );
    }
    if (data.containsKey('rel_path')) {
      context.handle(
        _relPathMeta,
        relPath.isAcceptableOrUnknown(data['rel_path']!, _relPathMeta),
      );
    } else if (isInserting) {
      context.missing(_relPathMeta);
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('file_size')) {
      context.handle(
        _fileSizeMeta,
        fileSize.isAcceptableOrUnknown(data['file_size']!, _fileSizeMeta),
      );
    }
    if (data.containsKey('episode_number')) {
      context.handle(
        _episodeNumberMeta,
        episodeNumber.isAcceptableOrUnknown(
          data['episode_number']!,
          _episodeNumberMeta,
        ),
      );
    }
    if (data.containsKey('sort_index')) {
      context.handle(
        _sortIndexMeta,
        sortIndex.isAcceptableOrUnknown(data['sort_index']!, _sortIndexMeta),
      );
    }
    if (data.containsKey('is_extra')) {
      context.handle(
        _isExtraMeta,
        isExtra.isAcceptableOrUnknown(data['is_extra']!, _isExtraMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('position_ms')) {
      context.handle(
        _positionMsMeta,
        positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta),
      );
    }
    if (data.containsKey('is_watched')) {
      context.handle(
        _isWatchedMeta,
        isWatched.isAcceptableOrUnknown(data['is_watched']!, _isWatchedMeta),
      );
    }
    if (data.containsKey('last_played_at')) {
      context.handle(
        _lastPlayedAtMeta,
        lastPlayedAt.isAcceptableOrUnknown(
          data['last_played_at']!,
          _lastPlayedAtMeta,
        ),
      );
    }
    if (data.containsKey('is_missing')) {
      context.handle(
        _isMissingMeta,
        isMissing.isAcceptableOrUnknown(data['is_missing']!, _isMissingMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {animeId, relPath},
  ];
  @override
  EpisodeRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EpisodeRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      animeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}anime_id'],
      )!,
      groupKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_key'],
      )!,
      relPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rel_path'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      fileSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_size'],
      )!,
      episodeNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}episode_number'],
      ),
      sortIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_index'],
      )!,
      isExtra: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_extra'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      positionMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position_ms'],
      )!,
      isWatched: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_watched'],
      )!,
      lastPlayedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_played_at'],
      ),
      isMissing: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_missing'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $EpisodeTableTable createAlias(String alias) {
    return $EpisodeTableTable(attachedDatabase, alias);
  }
}

class EpisodeRecord extends DataClass implements Insertable<EpisodeRecord> {
  final int id;
  final int animeId;

  /// First-level subfolder name relative to the anime folder, or `''` for
  /// files stored directly in the anime folder (shown as "Main").
  final String groupKey;

  /// Path relative to the anime folder, always using forward slashes.
  final String relPath;
  final String fileName;
  final int fileSize;
  final double? episodeNumber;
  final int sortIndex;
  final bool isExtra;
  final int? durationMs;
  final int positionMs;
  final bool isWatched;
  final DateTime? lastPlayedAt;
  final bool isMissing;
  final DateTime createdAt;
  const EpisodeRecord({
    required this.id,
    required this.animeId,
    required this.groupKey,
    required this.relPath,
    required this.fileName,
    required this.fileSize,
    this.episodeNumber,
    required this.sortIndex,
    required this.isExtra,
    this.durationMs,
    required this.positionMs,
    required this.isWatched,
    this.lastPlayedAt,
    required this.isMissing,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['anime_id'] = Variable<int>(animeId);
    map['group_key'] = Variable<String>(groupKey);
    map['rel_path'] = Variable<String>(relPath);
    map['file_name'] = Variable<String>(fileName);
    map['file_size'] = Variable<int>(fileSize);
    if (!nullToAbsent || episodeNumber != null) {
      map['episode_number'] = Variable<double>(episodeNumber);
    }
    map['sort_index'] = Variable<int>(sortIndex);
    map['is_extra'] = Variable<bool>(isExtra);
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    map['position_ms'] = Variable<int>(positionMs);
    map['is_watched'] = Variable<bool>(isWatched);
    if (!nullToAbsent || lastPlayedAt != null) {
      map['last_played_at'] = Variable<DateTime>(lastPlayedAt);
    }
    map['is_missing'] = Variable<bool>(isMissing);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  EpisodeTableCompanion toCompanion(bool nullToAbsent) {
    return EpisodeTableCompanion(
      id: Value(id),
      animeId: Value(animeId),
      groupKey: Value(groupKey),
      relPath: Value(relPath),
      fileName: Value(fileName),
      fileSize: Value(fileSize),
      episodeNumber: episodeNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(episodeNumber),
      sortIndex: Value(sortIndex),
      isExtra: Value(isExtra),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      positionMs: Value(positionMs),
      isWatched: Value(isWatched),
      lastPlayedAt: lastPlayedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastPlayedAt),
      isMissing: Value(isMissing),
      createdAt: Value(createdAt),
    );
  }

  factory EpisodeRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EpisodeRecord(
      id: serializer.fromJson<int>(json['id']),
      animeId: serializer.fromJson<int>(json['animeId']),
      groupKey: serializer.fromJson<String>(json['groupKey']),
      relPath: serializer.fromJson<String>(json['relPath']),
      fileName: serializer.fromJson<String>(json['fileName']),
      fileSize: serializer.fromJson<int>(json['fileSize']),
      episodeNumber: serializer.fromJson<double?>(json['episodeNumber']),
      sortIndex: serializer.fromJson<int>(json['sortIndex']),
      isExtra: serializer.fromJson<bool>(json['isExtra']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      positionMs: serializer.fromJson<int>(json['positionMs']),
      isWatched: serializer.fromJson<bool>(json['isWatched']),
      lastPlayedAt: serializer.fromJson<DateTime?>(json['lastPlayedAt']),
      isMissing: serializer.fromJson<bool>(json['isMissing']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'animeId': serializer.toJson<int>(animeId),
      'groupKey': serializer.toJson<String>(groupKey),
      'relPath': serializer.toJson<String>(relPath),
      'fileName': serializer.toJson<String>(fileName),
      'fileSize': serializer.toJson<int>(fileSize),
      'episodeNumber': serializer.toJson<double?>(episodeNumber),
      'sortIndex': serializer.toJson<int>(sortIndex),
      'isExtra': serializer.toJson<bool>(isExtra),
      'durationMs': serializer.toJson<int?>(durationMs),
      'positionMs': serializer.toJson<int>(positionMs),
      'isWatched': serializer.toJson<bool>(isWatched),
      'lastPlayedAt': serializer.toJson<DateTime?>(lastPlayedAt),
      'isMissing': serializer.toJson<bool>(isMissing),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  EpisodeRecord copyWith({
    int? id,
    int? animeId,
    String? groupKey,
    String? relPath,
    String? fileName,
    int? fileSize,
    Value<double?> episodeNumber = const Value.absent(),
    int? sortIndex,
    bool? isExtra,
    Value<int?> durationMs = const Value.absent(),
    int? positionMs,
    bool? isWatched,
    Value<DateTime?> lastPlayedAt = const Value.absent(),
    bool? isMissing,
    DateTime? createdAt,
  }) => EpisodeRecord(
    id: id ?? this.id,
    animeId: animeId ?? this.animeId,
    groupKey: groupKey ?? this.groupKey,
    relPath: relPath ?? this.relPath,
    fileName: fileName ?? this.fileName,
    fileSize: fileSize ?? this.fileSize,
    episodeNumber: episodeNumber.present
        ? episodeNumber.value
        : this.episodeNumber,
    sortIndex: sortIndex ?? this.sortIndex,
    isExtra: isExtra ?? this.isExtra,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    positionMs: positionMs ?? this.positionMs,
    isWatched: isWatched ?? this.isWatched,
    lastPlayedAt: lastPlayedAt.present ? lastPlayedAt.value : this.lastPlayedAt,
    isMissing: isMissing ?? this.isMissing,
    createdAt: createdAt ?? this.createdAt,
  );
  EpisodeRecord copyWithCompanion(EpisodeTableCompanion data) {
    return EpisodeRecord(
      id: data.id.present ? data.id.value : this.id,
      animeId: data.animeId.present ? data.animeId.value : this.animeId,
      groupKey: data.groupKey.present ? data.groupKey.value : this.groupKey,
      relPath: data.relPath.present ? data.relPath.value : this.relPath,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      fileSize: data.fileSize.present ? data.fileSize.value : this.fileSize,
      episodeNumber: data.episodeNumber.present
          ? data.episodeNumber.value
          : this.episodeNumber,
      sortIndex: data.sortIndex.present ? data.sortIndex.value : this.sortIndex,
      isExtra: data.isExtra.present ? data.isExtra.value : this.isExtra,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      positionMs: data.positionMs.present
          ? data.positionMs.value
          : this.positionMs,
      isWatched: data.isWatched.present ? data.isWatched.value : this.isWatched,
      lastPlayedAt: data.lastPlayedAt.present
          ? data.lastPlayedAt.value
          : this.lastPlayedAt,
      isMissing: data.isMissing.present ? data.isMissing.value : this.isMissing,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EpisodeRecord(')
          ..write('id: $id, ')
          ..write('animeId: $animeId, ')
          ..write('groupKey: $groupKey, ')
          ..write('relPath: $relPath, ')
          ..write('fileName: $fileName, ')
          ..write('fileSize: $fileSize, ')
          ..write('episodeNumber: $episodeNumber, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('isExtra: $isExtra, ')
          ..write('durationMs: $durationMs, ')
          ..write('positionMs: $positionMs, ')
          ..write('isWatched: $isWatched, ')
          ..write('lastPlayedAt: $lastPlayedAt, ')
          ..write('isMissing: $isMissing, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    animeId,
    groupKey,
    relPath,
    fileName,
    fileSize,
    episodeNumber,
    sortIndex,
    isExtra,
    durationMs,
    positionMs,
    isWatched,
    lastPlayedAt,
    isMissing,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EpisodeRecord &&
          other.id == this.id &&
          other.animeId == this.animeId &&
          other.groupKey == this.groupKey &&
          other.relPath == this.relPath &&
          other.fileName == this.fileName &&
          other.fileSize == this.fileSize &&
          other.episodeNumber == this.episodeNumber &&
          other.sortIndex == this.sortIndex &&
          other.isExtra == this.isExtra &&
          other.durationMs == this.durationMs &&
          other.positionMs == this.positionMs &&
          other.isWatched == this.isWatched &&
          other.lastPlayedAt == this.lastPlayedAt &&
          other.isMissing == this.isMissing &&
          other.createdAt == this.createdAt);
}

class EpisodeTableCompanion extends UpdateCompanion<EpisodeRecord> {
  final Value<int> id;
  final Value<int> animeId;
  final Value<String> groupKey;
  final Value<String> relPath;
  final Value<String> fileName;
  final Value<int> fileSize;
  final Value<double?> episodeNumber;
  final Value<int> sortIndex;
  final Value<bool> isExtra;
  final Value<int?> durationMs;
  final Value<int> positionMs;
  final Value<bool> isWatched;
  final Value<DateTime?> lastPlayedAt;
  final Value<bool> isMissing;
  final Value<DateTime> createdAt;
  const EpisodeTableCompanion({
    this.id = const Value.absent(),
    this.animeId = const Value.absent(),
    this.groupKey = const Value.absent(),
    this.relPath = const Value.absent(),
    this.fileName = const Value.absent(),
    this.fileSize = const Value.absent(),
    this.episodeNumber = const Value.absent(),
    this.sortIndex = const Value.absent(),
    this.isExtra = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.isWatched = const Value.absent(),
    this.lastPlayedAt = const Value.absent(),
    this.isMissing = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  EpisodeTableCompanion.insert({
    this.id = const Value.absent(),
    required int animeId,
    this.groupKey = const Value.absent(),
    required String relPath,
    required String fileName,
    this.fileSize = const Value.absent(),
    this.episodeNumber = const Value.absent(),
    this.sortIndex = const Value.absent(),
    this.isExtra = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.isWatched = const Value.absent(),
    this.lastPlayedAt = const Value.absent(),
    this.isMissing = const Value.absent(),
    required DateTime createdAt,
  }) : animeId = Value(animeId),
       relPath = Value(relPath),
       fileName = Value(fileName),
       createdAt = Value(createdAt);
  static Insertable<EpisodeRecord> custom({
    Expression<int>? id,
    Expression<int>? animeId,
    Expression<String>? groupKey,
    Expression<String>? relPath,
    Expression<String>? fileName,
    Expression<int>? fileSize,
    Expression<double>? episodeNumber,
    Expression<int>? sortIndex,
    Expression<bool>? isExtra,
    Expression<int>? durationMs,
    Expression<int>? positionMs,
    Expression<bool>? isWatched,
    Expression<DateTime>? lastPlayedAt,
    Expression<bool>? isMissing,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (animeId != null) 'anime_id': animeId,
      if (groupKey != null) 'group_key': groupKey,
      if (relPath != null) 'rel_path': relPath,
      if (fileName != null) 'file_name': fileName,
      if (fileSize != null) 'file_size': fileSize,
      if (episodeNumber != null) 'episode_number': episodeNumber,
      if (sortIndex != null) 'sort_index': sortIndex,
      if (isExtra != null) 'is_extra': isExtra,
      if (durationMs != null) 'duration_ms': durationMs,
      if (positionMs != null) 'position_ms': positionMs,
      if (isWatched != null) 'is_watched': isWatched,
      if (lastPlayedAt != null) 'last_played_at': lastPlayedAt,
      if (isMissing != null) 'is_missing': isMissing,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  EpisodeTableCompanion copyWith({
    Value<int>? id,
    Value<int>? animeId,
    Value<String>? groupKey,
    Value<String>? relPath,
    Value<String>? fileName,
    Value<int>? fileSize,
    Value<double?>? episodeNumber,
    Value<int>? sortIndex,
    Value<bool>? isExtra,
    Value<int?>? durationMs,
    Value<int>? positionMs,
    Value<bool>? isWatched,
    Value<DateTime?>? lastPlayedAt,
    Value<bool>? isMissing,
    Value<DateTime>? createdAt,
  }) {
    return EpisodeTableCompanion(
      id: id ?? this.id,
      animeId: animeId ?? this.animeId,
      groupKey: groupKey ?? this.groupKey,
      relPath: relPath ?? this.relPath,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      sortIndex: sortIndex ?? this.sortIndex,
      isExtra: isExtra ?? this.isExtra,
      durationMs: durationMs ?? this.durationMs,
      positionMs: positionMs ?? this.positionMs,
      isWatched: isWatched ?? this.isWatched,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      isMissing: isMissing ?? this.isMissing,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (animeId.present) {
      map['anime_id'] = Variable<int>(animeId.value);
    }
    if (groupKey.present) {
      map['group_key'] = Variable<String>(groupKey.value);
    }
    if (relPath.present) {
      map['rel_path'] = Variable<String>(relPath.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (fileSize.present) {
      map['file_size'] = Variable<int>(fileSize.value);
    }
    if (episodeNumber.present) {
      map['episode_number'] = Variable<double>(episodeNumber.value);
    }
    if (sortIndex.present) {
      map['sort_index'] = Variable<int>(sortIndex.value);
    }
    if (isExtra.present) {
      map['is_extra'] = Variable<bool>(isExtra.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    if (isWatched.present) {
      map['is_watched'] = Variable<bool>(isWatched.value);
    }
    if (lastPlayedAt.present) {
      map['last_played_at'] = Variable<DateTime>(lastPlayedAt.value);
    }
    if (isMissing.present) {
      map['is_missing'] = Variable<bool>(isMissing.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EpisodeTableCompanion(')
          ..write('id: $id, ')
          ..write('animeId: $animeId, ')
          ..write('groupKey: $groupKey, ')
          ..write('relPath: $relPath, ')
          ..write('fileName: $fileName, ')
          ..write('fileSize: $fileSize, ')
          ..write('episodeNumber: $episodeNumber, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('isExtra: $isExtra, ')
          ..write('durationMs: $durationMs, ')
          ..write('positionMs: $positionMs, ')
          ..write('isWatched: $isWatched, ')
          ..write('lastPlayedAt: $lastPlayedAt, ')
          ..write('isMissing: $isMissing, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $EpisodeGroupTableTable extends EpisodeGroupTable
    with TableInfo<$EpisodeGroupTableTable, EpisodeGroupRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EpisodeGroupTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _animeIdMeta = const VerificationMeta(
    'animeId',
  );
  @override
  late final GeneratedColumn<int> animeId = GeneratedColumn<int>(
    'anime_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES anime (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _groupKeyMeta = const VerificationMeta(
    'groupKey',
  );
  @override
  late final GeneratedColumn<String> groupKey = GeneratedColumn<String>(
    'group_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _thumbnailPathMeta = const VerificationMeta(
    'thumbnailPath',
  );
  @override
  late final GeneratedColumn<String> thumbnailPath = GeneratedColumn<String>(
    'thumbnail_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    animeId,
    groupKey,
    displayName,
    sortOrder,
    thumbnailPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'episode_group';
  @override
  VerificationContext validateIntegrity(
    Insertable<EpisodeGroupRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('anime_id')) {
      context.handle(
        _animeIdMeta,
        animeId.isAcceptableOrUnknown(data['anime_id']!, _animeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_animeIdMeta);
    }
    if (data.containsKey('group_key')) {
      context.handle(
        _groupKeyMeta,
        groupKey.isAcceptableOrUnknown(data['group_key']!, _groupKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_groupKeyMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('thumbnail_path')) {
      context.handle(
        _thumbnailPathMeta,
        thumbnailPath.isAcceptableOrUnknown(
          data['thumbnail_path']!,
          _thumbnailPathMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {animeId, groupKey};
  @override
  EpisodeGroupRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EpisodeGroupRecord(
      animeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}anime_id'],
      )!,
      groupKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_key'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      thumbnailPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_path'],
      ),
    );
  }

  @override
  $EpisodeGroupTableTable createAlias(String alias) {
    return $EpisodeGroupTableTable(attachedDatabase, alias);
  }
}

class EpisodeGroupRecord extends DataClass
    implements Insertable<EpisodeGroupRecord> {
  final int animeId;
  final String groupKey;
  final String? displayName;
  final int sortOrder;

  /// Optional season poster stored relative to `userdata/`, e.g.
  /// `thumbnails/12_s_a1b2c3.jpg`. Null means fall back to the main poster.
  final String? thumbnailPath;
  const EpisodeGroupRecord({
    required this.animeId,
    required this.groupKey,
    this.displayName,
    required this.sortOrder,
    this.thumbnailPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['anime_id'] = Variable<int>(animeId);
    map['group_key'] = Variable<String>(groupKey);
    if (!nullToAbsent || displayName != null) {
      map['display_name'] = Variable<String>(displayName);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || thumbnailPath != null) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath);
    }
    return map;
  }

  EpisodeGroupTableCompanion toCompanion(bool nullToAbsent) {
    return EpisodeGroupTableCompanion(
      animeId: Value(animeId),
      groupKey: Value(groupKey),
      displayName: displayName == null && nullToAbsent
          ? const Value.absent()
          : Value(displayName),
      sortOrder: Value(sortOrder),
      thumbnailPath: thumbnailPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailPath),
    );
  }

  factory EpisodeGroupRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EpisodeGroupRecord(
      animeId: serializer.fromJson<int>(json['animeId']),
      groupKey: serializer.fromJson<String>(json['groupKey']),
      displayName: serializer.fromJson<String?>(json['displayName']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      thumbnailPath: serializer.fromJson<String?>(json['thumbnailPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'animeId': serializer.toJson<int>(animeId),
      'groupKey': serializer.toJson<String>(groupKey),
      'displayName': serializer.toJson<String?>(displayName),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'thumbnailPath': serializer.toJson<String?>(thumbnailPath),
    };
  }

  EpisodeGroupRecord copyWith({
    int? animeId,
    String? groupKey,
    Value<String?> displayName = const Value.absent(),
    int? sortOrder,
    Value<String?> thumbnailPath = const Value.absent(),
  }) => EpisodeGroupRecord(
    animeId: animeId ?? this.animeId,
    groupKey: groupKey ?? this.groupKey,
    displayName: displayName.present ? displayName.value : this.displayName,
    sortOrder: sortOrder ?? this.sortOrder,
    thumbnailPath: thumbnailPath.present
        ? thumbnailPath.value
        : this.thumbnailPath,
  );
  EpisodeGroupRecord copyWithCompanion(EpisodeGroupTableCompanion data) {
    return EpisodeGroupRecord(
      animeId: data.animeId.present ? data.animeId.value : this.animeId,
      groupKey: data.groupKey.present ? data.groupKey.value : this.groupKey,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      thumbnailPath: data.thumbnailPath.present
          ? data.thumbnailPath.value
          : this.thumbnailPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EpisodeGroupRecord(')
          ..write('animeId: $animeId, ')
          ..write('groupKey: $groupKey, ')
          ..write('displayName: $displayName, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('thumbnailPath: $thumbnailPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(animeId, groupKey, displayName, sortOrder, thumbnailPath);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EpisodeGroupRecord &&
          other.animeId == this.animeId &&
          other.groupKey == this.groupKey &&
          other.displayName == this.displayName &&
          other.sortOrder == this.sortOrder &&
          other.thumbnailPath == this.thumbnailPath);
}

class EpisodeGroupTableCompanion extends UpdateCompanion<EpisodeGroupRecord> {
  final Value<int> animeId;
  final Value<String> groupKey;
  final Value<String?> displayName;
  final Value<int> sortOrder;
  final Value<String?> thumbnailPath;
  final Value<int> rowid;
  const EpisodeGroupTableCompanion({
    this.animeId = const Value.absent(),
    this.groupKey = const Value.absent(),
    this.displayName = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EpisodeGroupTableCompanion.insert({
    required int animeId,
    required String groupKey,
    this.displayName = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : animeId = Value(animeId),
       groupKey = Value(groupKey);
  static Insertable<EpisodeGroupRecord> custom({
    Expression<int>? animeId,
    Expression<String>? groupKey,
    Expression<String>? displayName,
    Expression<int>? sortOrder,
    Expression<String>? thumbnailPath,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (animeId != null) 'anime_id': animeId,
      if (groupKey != null) 'group_key': groupKey,
      if (displayName != null) 'display_name': displayName,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (thumbnailPath != null) 'thumbnail_path': thumbnailPath,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EpisodeGroupTableCompanion copyWith({
    Value<int>? animeId,
    Value<String>? groupKey,
    Value<String?>? displayName,
    Value<int>? sortOrder,
    Value<String?>? thumbnailPath,
    Value<int>? rowid,
  }) {
    return EpisodeGroupTableCompanion(
      animeId: animeId ?? this.animeId,
      groupKey: groupKey ?? this.groupKey,
      displayName: displayName ?? this.displayName,
      sortOrder: sortOrder ?? this.sortOrder,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (animeId.present) {
      map['anime_id'] = Variable<int>(animeId.value);
    }
    if (groupKey.present) {
      map['group_key'] = Variable<String>(groupKey.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (thumbnailPath.present) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EpisodeGroupTableCompanion(')
          ..write('animeId: $animeId, ')
          ..write('groupKey: $groupKey, ')
          ..write('displayName: $displayName, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingTableTable extends SettingTable
    with TableInfo<$SettingTableTable, SettingEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'setting';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingEntry(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingTableTable createAlias(String alias) {
    return $SettingTableTable(attachedDatabase, alias);
  }
}

class SettingEntry extends DataClass implements Insertable<SettingEntry> {
  final String key;
  final String value;
  const SettingEntry({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingTableCompanion toCompanion(bool nullToAbsent) {
    return SettingTableCompanion(key: Value(key), value: Value(value));
  }

  factory SettingEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingEntry(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SettingEntry copyWith({String? key, String? value}) =>
      SettingEntry(key: key ?? this.key, value: value ?? this.value);
  SettingEntry copyWithCompanion(SettingTableCompanion data) {
    return SettingEntry(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingEntry(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingEntry &&
          other.key == this.key &&
          other.value == this.value);
}

class SettingTableCompanion extends UpdateCompanion<SettingEntry> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingTableCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingTableCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingEntry> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingTableCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingTableCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingTableCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $AnimeTableTable animeTable = $AnimeTableTable(this);
  late final $CategoryTableTable categoryTable = $CategoryTableTable(this);
  late final $AnimeCategoryTableTable animeCategoryTable =
      $AnimeCategoryTableTable(this);
  late final $HomeTabTableTable homeTabTable = $HomeTabTableTable(this);
  late final $AnimeHomeTabTableTable animeHomeTabTable =
      $AnimeHomeTabTableTable(this);
  late final $EpisodeTableTable episodeTable = $EpisodeTableTable(this);
  late final $EpisodeGroupTableTable episodeGroupTable =
      $EpisodeGroupTableTable(this);
  late final $SettingTableTable settingTable = $SettingTableTable(this);
  late final Index idxAnimeTitle = Index(
    'idx_anime_title',
    'CREATE INDEX idx_anime_title ON anime (title COLLATE NOCASE)',
  );
  late final Index idxAnimeFavorite = Index(
    'idx_anime_favorite',
    'CREATE INDEX idx_anime_favorite ON anime (is_favorite)',
  );
  late final Index idxEpisodeAnime = Index(
    'idx_episode_anime',
    'CREATE INDEX idx_episode_anime ON episode (anime_id, group_key, sort_index)',
  );
  late final Index idxEpisodeLastPlayed = Index(
    'idx_episode_last_played',
    'CREATE INDEX idx_episode_last_played ON episode (last_played_at DESC)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    animeTable,
    categoryTable,
    animeCategoryTable,
    homeTabTable,
    animeHomeTabTable,
    episodeTable,
    episodeGroupTable,
    settingTable,
    idxAnimeTitle,
    idxAnimeFavorite,
    idxEpisodeAnime,
    idxEpisodeLastPlayed,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'anime',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('anime_category', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'category',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('anime_category', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'anime',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('anime_home_tab', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'home_tab',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('anime_home_tab', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'anime',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('episode', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'anime',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('episode_group', kind: UpdateKind.delete)],
    ),
  ]);
  @override
  DriftDatabaseOptions get options =>
      const DriftDatabaseOptions(storeDateTimeAsText: true);
}

typedef $$AnimeTableTableCreateCompanionBuilder = AnimeTableCompanion Function({
  Value<int> id,
  required String title,
  required String folderPath,
  Value<String?> thumbnailPath,
  Value<String?> description,
  Value<int?> episodeCurrent,
  Value<int?> episodeTotal,
  Value<String> watchStatus,
  Value<bool> isFavorite,
  Value<int?> videoCount,
  Value<DateTime?> lastScannedAt,
  required DateTime createdAt,
  required DateTime updatedAt,
});
typedef $$AnimeTableTableUpdateCompanionBuilder = AnimeTableCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<String> folderPath,
  Value<String?> thumbnailPath,
  Value<String?> description,
  Value<int?> episodeCurrent,
  Value<int?> episodeTotal,
  Value<String> watchStatus,
  Value<bool> isFavorite,
  Value<int?> videoCount,
  Value<DateTime?> lastScannedAt,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$AnimeTableTableReferences
    extends BaseReferences<_$AppDatabase, $AnimeTableTable, AnimeRecord> {
  $$AnimeTableTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AnimeCategoryTableTable, List<AnimeCategoryLink>>
  _animeCategoryTableRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.animeCategoryTable,
        aliasName: 'anime__id__anime_category__anime_id',
      );

  $$AnimeCategoryTableTableProcessedTableManager get animeCategoryTableRefs {
    final manager = $$AnimeCategoryTableTableTableManager(
      $_db,
      $_db.animeCategoryTable,
    ).filter((f) => f.animeId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _animeCategoryTableRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AnimeHomeTabTableTable, List<AnimeHomeTabLink>>
  _animeHomeTabTableRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.animeHomeTabTable,
        aliasName: 'anime__id__anime_home_tab__anime_id',
      );

  $$AnimeHomeTabTableTableProcessedTableManager get animeHomeTabTableRefs {
    final manager = $$AnimeHomeTabTableTableTableManager(
      $_db,
      $_db.animeHomeTabTable,
    ).filter((f) => f.animeId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _animeHomeTabTableRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$EpisodeTableTable, List<EpisodeRecord>>
  _episodeTableRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.episodeTable,
    aliasName: 'anime__id__episode__anime_id',
  );

  $$EpisodeTableTableProcessedTableManager get episodeTableRefs {
    final manager = $$EpisodeTableTableTableManager(
      $_db,
      $_db.episodeTable,
    ).filter((f) => f.animeId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_episodeTableRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$EpisodeGroupTableTable, List<EpisodeGroupRecord>>
  _episodeGroupTableRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.episodeGroupTable,
        aliasName: 'anime__id__episode_group__anime_id',
      );

  $$EpisodeGroupTableTableProcessedTableManager get episodeGroupTableRefs {
    final manager = $$EpisodeGroupTableTableTableManager(
      $_db,
      $_db.episodeGroupTable,
    ).filter((f) => f.animeId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _episodeGroupTableRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AnimeTableTableFilterComposer
    extends Composer<_$AppDatabase, $AnimeTableTable> {
  $$AnimeTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get episodeCurrent => $composableBuilder(
    column: $table.episodeCurrent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get episodeTotal => $composableBuilder(
    column: $table.episodeTotal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get watchStatus => $composableBuilder(
    column: $table.watchStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> animeCategoryTableRefs(
    Expression<bool> Function($$AnimeCategoryTableTableFilterComposer f) f,
  ) {
    final $$AnimeCategoryTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.animeCategoryTable,
      getReferencedColumn: (t) => t.animeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeCategoryTableTableFilterComposer(
            $db: $db,
            $table: $db.animeCategoryTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> animeHomeTabTableRefs(
    Expression<bool> Function($$AnimeHomeTabTableTableFilterComposer f) f,
  ) {
    final $$AnimeHomeTabTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.animeHomeTabTable,
      getReferencedColumn: (t) => t.animeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeHomeTabTableTableFilterComposer(
            $db: $db,
            $table: $db.animeHomeTabTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> episodeTableRefs(
    Expression<bool> Function($$EpisodeTableTableFilterComposer f) f,
  ) {
    final $$EpisodeTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.episodeTable,
      getReferencedColumn: (t) => t.animeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EpisodeTableTableFilterComposer(
            $db: $db,
            $table: $db.episodeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> episodeGroupTableRefs(
    Expression<bool> Function($$EpisodeGroupTableTableFilterComposer f) f,
  ) {
    final $$EpisodeGroupTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.episodeGroupTable,
      getReferencedColumn: (t) => t.animeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EpisodeGroupTableTableFilterComposer(
            $db: $db,
            $table: $db.episodeGroupTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AnimeTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AnimeTableTable> {
  $$AnimeTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get episodeCurrent => $composableBuilder(
    column: $table.episodeCurrent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get episodeTotal => $composableBuilder(
    column: $table.episodeTotal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get watchStatus => $composableBuilder(
    column: $table.watchStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AnimeTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AnimeTableTable> {
  $$AnimeTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get episodeCurrent => $composableBuilder(
    column: $table.episodeCurrent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get episodeTotal => $composableBuilder(
    column: $table.episodeTotal,
    builder: (column) => column,
  );

  GeneratedColumn<String> get watchStatus => $composableBuilder(
    column: $table.watchStatus,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => column,
  );

  GeneratedColumn<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> animeCategoryTableRefs<T extends Object>(
    Expression<T> Function($$AnimeCategoryTableTableAnnotationComposer a) f,
  ) {
    final $$AnimeCategoryTableTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.animeCategoryTable,
          getReferencedColumn: (t) => t.animeId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AnimeCategoryTableTableAnnotationComposer(
                $db: $db,
                $table: $db.animeCategoryTable,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> animeHomeTabTableRefs<T extends Object>(
    Expression<T> Function($$AnimeHomeTabTableTableAnnotationComposer a) f,
  ) {
    final $$AnimeHomeTabTableTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.animeHomeTabTable,
          getReferencedColumn: (t) => t.animeId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AnimeHomeTabTableTableAnnotationComposer(
                $db: $db,
                $table: $db.animeHomeTabTable,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> episodeTableRefs<T extends Object>(
    Expression<T> Function($$EpisodeTableTableAnnotationComposer a) f,
  ) {
    final $$EpisodeTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.episodeTable,
      getReferencedColumn: (t) => t.animeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EpisodeTableTableAnnotationComposer(
            $db: $db,
            $table: $db.episodeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> episodeGroupTableRefs<T extends Object>(
    Expression<T> Function($$EpisodeGroupTableTableAnnotationComposer a) f,
  ) {
    final $$EpisodeGroupTableTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.episodeGroupTable,
          getReferencedColumn: (t) => t.animeId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$EpisodeGroupTableTableAnnotationComposer(
                $db: $db,
                $table: $db.episodeGroupTable,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$AnimeTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AnimeTableTable,
          AnimeRecord,
          $$AnimeTableTableFilterComposer,
          $$AnimeTableTableOrderingComposer,
          $$AnimeTableTableAnnotationComposer,
          $$AnimeTableTableCreateCompanionBuilder,
          $$AnimeTableTableUpdateCompanionBuilder,
          (AnimeRecord, $$AnimeTableTableReferences),
          AnimeRecord,
          PrefetchHooks Function({
            bool animeCategoryTableRefs,
            bool animeHomeTabTableRefs,
            bool episodeTableRefs,
            bool episodeGroupTableRefs,
          })
        > {
  $$AnimeTableTableTableManager(_$AppDatabase db, $AnimeTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnimeTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnimeTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnimeTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> folderPath = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> episodeCurrent = const Value.absent(),
                Value<int?> episodeTotal = const Value.absent(),
                Value<String> watchStatus = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int?> videoCount = const Value.absent(),
                Value<DateTime?> lastScannedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => AnimeTableCompanion(
                id: id,
                title: title,
                folderPath: folderPath,
                thumbnailPath: thumbnailPath,
                description: description,
                episodeCurrent: episodeCurrent,
                episodeTotal: episodeTotal,
                watchStatus: watchStatus,
                isFavorite: isFavorite,
                videoCount: videoCount,
                lastScannedAt: lastScannedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String title,
                required String folderPath,
                Value<String?> thumbnailPath = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> episodeCurrent = const Value.absent(),
                Value<int?> episodeTotal = const Value.absent(),
                Value<String> watchStatus = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int?> videoCount = const Value.absent(),
                Value<DateTime?> lastScannedAt = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
              }) => AnimeTableCompanion.insert(
                id: id,
                title: title,
                folderPath: folderPath,
                thumbnailPath: thumbnailPath,
                description: description,
                episodeCurrent: episodeCurrent,
                episodeTotal: episodeTotal,
                watchStatus: watchStatus,
                isFavorite: isFavorite,
                videoCount: videoCount,
                lastScannedAt: lastScannedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AnimeTableTable, AnimeRecord>(table),
                  $$AnimeTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                animeCategoryTableRefs = false,
                animeHomeTabTableRefs = false,
                episodeTableRefs = false,
                episodeGroupTableRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (animeCategoryTableRefs) db.animeCategoryTable,
                    if (animeHomeTabTableRefs) db.animeHomeTabTable,
                    if (episodeTableRefs) db.episodeTable,
                    if (episodeGroupTableRefs) db.episodeGroupTable,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (animeCategoryTableRefs)
                        await $_getPrefetchedDataByColumns<
                          AnimeRecord,
                          $AnimeTableTable,
                          AnimeCategoryLink,
                          $AnimeCategoryTableTable
                        >(
                          currentTable: table,
                          referencedTable: $$AnimeTableTableReferences
                              ._animeCategoryTableRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AnimeTableTableReferences(
                                db,
                                table,
                                p0,
                              ).animeCategoryTableRefs,
                          currentColumn: 'id',
                          referencedColumn: 'anime_id',
                          typedResults: items,
                        ),
                      if (animeHomeTabTableRefs)
                        await $_getPrefetchedDataByColumns<
                          AnimeRecord,
                          $AnimeTableTable,
                          AnimeHomeTabLink,
                          $AnimeHomeTabTableTable
                        >(
                          currentTable: table,
                          referencedTable: $$AnimeTableTableReferences
                              ._animeHomeTabTableRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AnimeTableTableReferences(
                                db,
                                table,
                                p0,
                              ).animeHomeTabTableRefs,
                          currentColumn: 'id',
                          referencedColumn: 'anime_id',
                          typedResults: items,
                        ),
                      if (episodeTableRefs)
                        await $_getPrefetchedDataByColumns<
                          AnimeRecord,
                          $AnimeTableTable,
                          EpisodeRecord,
                          $EpisodeTableTable
                        >(
                          currentTable: table,
                          referencedTable: $$AnimeTableTableReferences
                              ._episodeTableRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AnimeTableTableReferences(
                                db,
                                table,
                                p0,
                              ).episodeTableRefs,
                          currentColumn: 'id',
                          referencedColumn: 'anime_id',
                          typedResults: items,
                        ),
                      if (episodeGroupTableRefs)
                        await $_getPrefetchedDataByColumns<
                          AnimeRecord,
                          $AnimeTableTable,
                          EpisodeGroupRecord,
                          $EpisodeGroupTableTable
                        >(
                          currentTable: table,
                          referencedTable: $$AnimeTableTableReferences
                              ._episodeGroupTableRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AnimeTableTableReferences(
                                db,
                                table,
                                p0,
                              ).episodeGroupTableRefs,
                          currentColumn: 'id',
                          referencedColumn: 'anime_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$AnimeTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AnimeTableTable,
      AnimeRecord,
      $$AnimeTableTableFilterComposer,
      $$AnimeTableTableOrderingComposer,
      $$AnimeTableTableAnnotationComposer,
      $$AnimeTableTableCreateCompanionBuilder,
      $$AnimeTableTableUpdateCompanionBuilder,
      (AnimeRecord, $$AnimeTableTableReferences),
      AnimeRecord,
      PrefetchHooks Function({
        bool animeCategoryTableRefs,
        bool animeHomeTabTableRefs,
        bool episodeTableRefs,
        bool episodeGroupTableRefs,
      })
    >;
typedef $$CategoryTableTableCreateCompanionBuilder =
    CategoryTableCompanion Function({
      Value<int> id,
      required String name,
      Value<int> sortOrder,
    });
typedef $$CategoryTableTableUpdateCompanionBuilder =
    CategoryTableCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> sortOrder,
    });

final class $$CategoryTableTableReferences
    extends BaseReferences<_$AppDatabase, $CategoryTableTable, Category> {
  $$CategoryTableTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$AnimeCategoryTableTable, List<AnimeCategoryLink>>
  _animeCategoryTableRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.animeCategoryTable,
        aliasName: 'category__id__anime_category__category_id',
      );

  $$AnimeCategoryTableTableProcessedTableManager get animeCategoryTableRefs {
    final manager = $$AnimeCategoryTableTableTableManager(
      $_db,
      $_db.animeCategoryTable,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _animeCategoryTableRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CategoryTableTableFilterComposer
    extends Composer<_$AppDatabase, $CategoryTableTable> {
  $$CategoryTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> animeCategoryTableRefs(
    Expression<bool> Function($$AnimeCategoryTableTableFilterComposer f) f,
  ) {
    final $$AnimeCategoryTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.animeCategoryTable,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeCategoryTableTableFilterComposer(
            $db: $db,
            $table: $db.animeCategoryTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CategoryTableTableOrderingComposer
    extends Composer<_$AppDatabase, $CategoryTableTable> {
  $$CategoryTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CategoryTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $CategoryTableTable> {
  $$CategoryTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  Expression<T> animeCategoryTableRefs<T extends Object>(
    Expression<T> Function($$AnimeCategoryTableTableAnnotationComposer a) f,
  ) {
    final $$AnimeCategoryTableTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.animeCategoryTable,
          getReferencedColumn: (t) => t.categoryId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AnimeCategoryTableTableAnnotationComposer(
                $db: $db,
                $table: $db.animeCategoryTable,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CategoryTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CategoryTableTable,
          Category,
          $$CategoryTableTableFilterComposer,
          $$CategoryTableTableOrderingComposer,
          $$CategoryTableTableAnnotationComposer,
          $$CategoryTableTableCreateCompanionBuilder,
          $$CategoryTableTableUpdateCompanionBuilder,
          (Category, $$CategoryTableTableReferences),
          Category,
          PrefetchHooks Function({bool animeCategoryTableRefs})
        > {
  $$CategoryTableTableTableManager(_$AppDatabase db, $CategoryTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoryTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoryTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoryTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
              }) => CategoryTableCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<int> sortOrder = const Value.absent(),
              }) => CategoryTableCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoryTableTable, Category>(table),
                  $$CategoryTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeCategoryTableRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (animeCategoryTableRefs) db.animeCategoryTable,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (animeCategoryTableRefs)
                    await $_getPrefetchedDataByColumns<
                      Category,
                      $CategoryTableTable,
                      AnimeCategoryLink,
                      $AnimeCategoryTableTable
                    >(
                      currentTable: table,
                      referencedTable: $$CategoryTableTableReferences
                          ._animeCategoryTableRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CategoryTableTableReferences(
                            db,
                            table,
                            p0,
                          ).animeCategoryTableRefs,
                      currentColumn: 'id',
                      referencedColumn: 'category_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CategoryTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CategoryTableTable,
      Category,
      $$CategoryTableTableFilterComposer,
      $$CategoryTableTableOrderingComposer,
      $$CategoryTableTableAnnotationComposer,
      $$CategoryTableTableCreateCompanionBuilder,
      $$CategoryTableTableUpdateCompanionBuilder,
      (Category, $$CategoryTableTableReferences),
      Category,
      PrefetchHooks Function({bool animeCategoryTableRefs})
    >;
typedef $$AnimeCategoryTableTableCreateCompanionBuilder =
    AnimeCategoryTableCompanion Function({
      required int animeId,
      required int categoryId,
      Value<int> rowid,
    });
typedef $$AnimeCategoryTableTableUpdateCompanionBuilder =
    AnimeCategoryTableCompanion Function({
      Value<int> animeId,
      Value<int> categoryId,
      Value<int> rowid,
    });

final class $$AnimeCategoryTableTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $AnimeCategoryTableTable,
          AnimeCategoryLink
        > {
  $$AnimeCategoryTableTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AnimeTableTable _animeIdTable(_$AppDatabase db) =>
      db.animeTable.createAlias('anime_category__anime_id__anime__id');

  $$AnimeTableTableProcessedTableManager get animeId {
    final $_column = $_itemColumn<int>('anime_id')!;

    final manager = $$AnimeTableTableTableManager(
      $_db,
      $_db.animeTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_animeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CategoryTableTable _categoryIdTable(_$AppDatabase db) =>
      db.categoryTable.createAlias('anime_category__category_id__category__id');

  $$CategoryTableTableProcessedTableManager get categoryId {
    final $_column = $_itemColumn<int>('category_id')!;

    final manager = $$CategoryTableTableTableManager(
      $_db,
      $_db.categoryTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AnimeCategoryTableTableFilterComposer
    extends Composer<_$AppDatabase, $AnimeCategoryTableTable> {
  $$AnimeCategoryTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableFilterComposer get animeId {
    final $$AnimeTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableFilterComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoryTableTableFilterComposer get categoryId {
    final $$CategoryTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryTableTableFilterComposer(
            $db: $db,
            $table: $db.categoryTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeCategoryTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AnimeCategoryTableTable> {
  $$AnimeCategoryTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableOrderingComposer get animeId {
    final $$AnimeTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableOrderingComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoryTableTableOrderingComposer get categoryId {
    final $$CategoryTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryTableTableOrderingComposer(
            $db: $db,
            $table: $db.categoryTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeCategoryTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AnimeCategoryTableTable> {
  $$AnimeCategoryTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableAnnotationComposer get animeId {
    final $$AnimeTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableAnnotationComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoryTableTableAnnotationComposer get categoryId {
    final $$CategoryTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryTableTableAnnotationComposer(
            $db: $db,
            $table: $db.categoryTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeCategoryTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AnimeCategoryTableTable,
          AnimeCategoryLink,
          $$AnimeCategoryTableTableFilterComposer,
          $$AnimeCategoryTableTableOrderingComposer,
          $$AnimeCategoryTableTableAnnotationComposer,
          $$AnimeCategoryTableTableCreateCompanionBuilder,
          $$AnimeCategoryTableTableUpdateCompanionBuilder,
          (AnimeCategoryLink, $$AnimeCategoryTableTableReferences),
          AnimeCategoryLink,
          PrefetchHooks Function({bool animeId, bool categoryId})
        > {
  $$AnimeCategoryTableTableTableManager(
    _$AppDatabase db,
    $AnimeCategoryTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnimeCategoryTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnimeCategoryTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnimeCategoryTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> animeId = const Value.absent(),
                Value<int> categoryId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AnimeCategoryTableCompanion(
                animeId: animeId,
                categoryId: categoryId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int animeId,
                required int categoryId,
                Value<int> rowid = const Value.absent(),
              }) => AnimeCategoryTableCompanion.insert(
                animeId: animeId,
                categoryId: categoryId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AnimeCategoryTableTable, AnimeCategoryLink>(
                    table,
                  ),
                  $$AnimeCategoryTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeId = false, categoryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (animeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.animeId,
                        referencedTable: $$AnimeCategoryTableTableReferences
                            ._animeIdTable(db),
                        referencedColumn: $$AnimeCategoryTableTableReferences
                            ._animeIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (categoryId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.categoryId,
                        referencedTable: $$AnimeCategoryTableTableReferences
                            ._categoryIdTable(db),
                        referencedColumn: $$AnimeCategoryTableTableReferences
                            ._categoryIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AnimeCategoryTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AnimeCategoryTableTable,
      AnimeCategoryLink,
      $$AnimeCategoryTableTableFilterComposer,
      $$AnimeCategoryTableTableOrderingComposer,
      $$AnimeCategoryTableTableAnnotationComposer,
      $$AnimeCategoryTableTableCreateCompanionBuilder,
      $$AnimeCategoryTableTableUpdateCompanionBuilder,
      (AnimeCategoryLink, $$AnimeCategoryTableTableReferences),
      AnimeCategoryLink,
      PrefetchHooks Function({bool animeId, bool categoryId})
    >;
typedef $$HomeTabTableTableCreateCompanionBuilder =
    HomeTabTableCompanion Function({
      Value<int> id,
      required String name,
      Value<int> sortOrder,
      Value<bool> isDefault,
    });
typedef $$HomeTabTableTableUpdateCompanionBuilder =
    HomeTabTableCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> sortOrder,
      Value<bool> isDefault,
    });

final class $$HomeTabTableTableReferences
    extends BaseReferences<_$AppDatabase, $HomeTabTableTable, HomeTab> {
  $$HomeTabTableTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AnimeHomeTabTableTable, List<AnimeHomeTabLink>>
  _animeHomeTabTableRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.animeHomeTabTable,
        aliasName: 'home_tab__id__anime_home_tab__home_tab_id',
      );

  $$AnimeHomeTabTableTableProcessedTableManager get animeHomeTabTableRefs {
    final manager = $$AnimeHomeTabTableTableTableManager(
      $_db,
      $_db.animeHomeTabTable,
    ).filter((f) => f.homeTabId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _animeHomeTabTableRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$HomeTabTableTableFilterComposer
    extends Composer<_$AppDatabase, $HomeTabTableTable> {
  $$HomeTabTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> animeHomeTabTableRefs(
    Expression<bool> Function($$AnimeHomeTabTableTableFilterComposer f) f,
  ) {
    final $$AnimeHomeTabTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.animeHomeTabTable,
      getReferencedColumn: (t) => t.homeTabId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeHomeTabTableTableFilterComposer(
            $db: $db,
            $table: $db.animeHomeTabTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HomeTabTableTableOrderingComposer
    extends Composer<_$AppDatabase, $HomeTabTableTable> {
  $$HomeTabTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HomeTabTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $HomeTabTableTable> {
  $$HomeTabTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get isDefault =>
      $composableBuilder(column: $table.isDefault, builder: (column) => column);

  Expression<T> animeHomeTabTableRefs<T extends Object>(
    Expression<T> Function($$AnimeHomeTabTableTableAnnotationComposer a) f,
  ) {
    final $$AnimeHomeTabTableTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.animeHomeTabTable,
          getReferencedColumn: (t) => t.homeTabId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AnimeHomeTabTableTableAnnotationComposer(
                $db: $db,
                $table: $db.animeHomeTabTable,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$HomeTabTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HomeTabTableTable,
          HomeTab,
          $$HomeTabTableTableFilterComposer,
          $$HomeTabTableTableOrderingComposer,
          $$HomeTabTableTableAnnotationComposer,
          $$HomeTabTableTableCreateCompanionBuilder,
          $$HomeTabTableTableUpdateCompanionBuilder,
          (HomeTab, $$HomeTabTableTableReferences),
          HomeTab,
          PrefetchHooks Function({bool animeHomeTabTableRefs})
        > {
  $$HomeTabTableTableTableManager(_$AppDatabase db, $HomeTabTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HomeTabTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HomeTabTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HomeTabTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
              }) => HomeTabTableCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
                isDefault: isDefault,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<int> sortOrder = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
              }) => HomeTabTableCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
                isDefault: isDefault,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HomeTabTableTable, HomeTab>(table),
                  $$HomeTabTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeHomeTabTableRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (animeHomeTabTableRefs) db.animeHomeTabTable,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (animeHomeTabTableRefs)
                    await $_getPrefetchedDataByColumns<
                      HomeTab,
                      $HomeTabTableTable,
                      AnimeHomeTabLink,
                      $AnimeHomeTabTableTable
                    >(
                      currentTable: table,
                      referencedTable: $$HomeTabTableTableReferences
                          ._animeHomeTabTableRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$HomeTabTableTableReferences(
                            db,
                            table,
                            p0,
                          ).animeHomeTabTableRefs,
                      currentColumn: 'id',
                      referencedColumn: 'home_tab_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$HomeTabTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HomeTabTableTable,
      HomeTab,
      $$HomeTabTableTableFilterComposer,
      $$HomeTabTableTableOrderingComposer,
      $$HomeTabTableTableAnnotationComposer,
      $$HomeTabTableTableCreateCompanionBuilder,
      $$HomeTabTableTableUpdateCompanionBuilder,
      (HomeTab, $$HomeTabTableTableReferences),
      HomeTab,
      PrefetchHooks Function({bool animeHomeTabTableRefs})
    >;
typedef $$AnimeHomeTabTableTableCreateCompanionBuilder =
    AnimeHomeTabTableCompanion Function({
      required int animeId,
      required int homeTabId,
      Value<int> rowid,
    });
typedef $$AnimeHomeTabTableTableUpdateCompanionBuilder =
    AnimeHomeTabTableCompanion Function({
      Value<int> animeId,
      Value<int> homeTabId,
      Value<int> rowid,
    });

final class $$AnimeHomeTabTableTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $AnimeHomeTabTableTable,
          AnimeHomeTabLink
        > {
  $$AnimeHomeTabTableTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AnimeTableTable _animeIdTable(_$AppDatabase db) =>
      db.animeTable.createAlias('anime_home_tab__anime_id__anime__id');

  $$AnimeTableTableProcessedTableManager get animeId {
    final $_column = $_itemColumn<int>('anime_id')!;

    final manager = $$AnimeTableTableTableManager(
      $_db,
      $_db.animeTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_animeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $HomeTabTableTable _homeTabIdTable(_$AppDatabase db) =>
      db.homeTabTable.createAlias('anime_home_tab__home_tab_id__home_tab__id');

  $$HomeTabTableTableProcessedTableManager get homeTabId {
    final $_column = $_itemColumn<int>('home_tab_id')!;

    final manager = $$HomeTabTableTableTableManager(
      $_db,
      $_db.homeTabTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_homeTabIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AnimeHomeTabTableTableFilterComposer
    extends Composer<_$AppDatabase, $AnimeHomeTabTableTable> {
  $$AnimeHomeTabTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableFilterComposer get animeId {
    final $$AnimeTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableFilterComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$HomeTabTableTableFilterComposer get homeTabId {
    final $$HomeTabTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.homeTabId,
      referencedTable: $db.homeTabTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HomeTabTableTableFilterComposer(
            $db: $db,
            $table: $db.homeTabTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeHomeTabTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AnimeHomeTabTableTable> {
  $$AnimeHomeTabTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableOrderingComposer get animeId {
    final $$AnimeTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableOrderingComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$HomeTabTableTableOrderingComposer get homeTabId {
    final $$HomeTabTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.homeTabId,
      referencedTable: $db.homeTabTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HomeTabTableTableOrderingComposer(
            $db: $db,
            $table: $db.homeTabTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeHomeTabTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AnimeHomeTabTableTable> {
  $$AnimeHomeTabTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$AnimeTableTableAnnotationComposer get animeId {
    final $$AnimeTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableAnnotationComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$HomeTabTableTableAnnotationComposer get homeTabId {
    final $$HomeTabTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.homeTabId,
      referencedTable: $db.homeTabTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HomeTabTableTableAnnotationComposer(
            $db: $db,
            $table: $db.homeTabTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnimeHomeTabTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AnimeHomeTabTableTable,
          AnimeHomeTabLink,
          $$AnimeHomeTabTableTableFilterComposer,
          $$AnimeHomeTabTableTableOrderingComposer,
          $$AnimeHomeTabTableTableAnnotationComposer,
          $$AnimeHomeTabTableTableCreateCompanionBuilder,
          $$AnimeHomeTabTableTableUpdateCompanionBuilder,
          (AnimeHomeTabLink, $$AnimeHomeTabTableTableReferences),
          AnimeHomeTabLink,
          PrefetchHooks Function({bool animeId, bool homeTabId})
        > {
  $$AnimeHomeTabTableTableTableManager(
    _$AppDatabase db,
    $AnimeHomeTabTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnimeHomeTabTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnimeHomeTabTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnimeHomeTabTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> animeId = const Value.absent(),
                Value<int> homeTabId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AnimeHomeTabTableCompanion(
                animeId: animeId,
                homeTabId: homeTabId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int animeId,
                required int homeTabId,
                Value<int> rowid = const Value.absent(),
              }) => AnimeHomeTabTableCompanion.insert(
                animeId: animeId,
                homeTabId: homeTabId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AnimeHomeTabTableTable, AnimeHomeTabLink>(table),
                  $$AnimeHomeTabTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeId = false, homeTabId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (animeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.animeId,
                        referencedTable: $$AnimeHomeTabTableTableReferences
                            ._animeIdTable(db),
                        referencedColumn: $$AnimeHomeTabTableTableReferences
                            ._animeIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (homeTabId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.homeTabId,
                        referencedTable: $$AnimeHomeTabTableTableReferences
                            ._homeTabIdTable(db),
                        referencedColumn: $$AnimeHomeTabTableTableReferences
                            ._homeTabIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AnimeHomeTabTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AnimeHomeTabTableTable,
      AnimeHomeTabLink,
      $$AnimeHomeTabTableTableFilterComposer,
      $$AnimeHomeTabTableTableOrderingComposer,
      $$AnimeHomeTabTableTableAnnotationComposer,
      $$AnimeHomeTabTableTableCreateCompanionBuilder,
      $$AnimeHomeTabTableTableUpdateCompanionBuilder,
      (AnimeHomeTabLink, $$AnimeHomeTabTableTableReferences),
      AnimeHomeTabLink,
      PrefetchHooks Function({bool animeId, bool homeTabId})
    >;
typedef $$EpisodeTableTableCreateCompanionBuilder =
    EpisodeTableCompanion Function({
      Value<int> id,
      required int animeId,
      Value<String> groupKey,
      required String relPath,
      required String fileName,
      Value<int> fileSize,
      Value<double?> episodeNumber,
      Value<int> sortIndex,
      Value<bool> isExtra,
      Value<int?> durationMs,
      Value<int> positionMs,
      Value<bool> isWatched,
      Value<DateTime?> lastPlayedAt,
      Value<bool> isMissing,
      required DateTime createdAt,
    });
typedef $$EpisodeTableTableUpdateCompanionBuilder =
    EpisodeTableCompanion Function({
      Value<int> id,
      Value<int> animeId,
      Value<String> groupKey,
      Value<String> relPath,
      Value<String> fileName,
      Value<int> fileSize,
      Value<double?> episodeNumber,
      Value<int> sortIndex,
      Value<bool> isExtra,
      Value<int?> durationMs,
      Value<int> positionMs,
      Value<bool> isWatched,
      Value<DateTime?> lastPlayedAt,
      Value<bool> isMissing,
      Value<DateTime> createdAt,
    });

final class $$EpisodeTableTableReferences
    extends BaseReferences<_$AppDatabase, $EpisodeTableTable, EpisodeRecord> {
  $$EpisodeTableTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AnimeTableTable _animeIdTable(_$AppDatabase db) =>
      db.animeTable.createAlias('episode__anime_id__anime__id');

  $$AnimeTableTableProcessedTableManager get animeId {
    final $_column = $_itemColumn<int>('anime_id')!;

    final manager = $$AnimeTableTableTableManager(
      $_db,
      $_db.animeTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_animeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$EpisodeTableTableFilterComposer
    extends Composer<_$AppDatabase, $EpisodeTableTable> {
  $$EpisodeTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get groupKey => $composableBuilder(
    column: $table.groupKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relPath => $composableBuilder(
    column: $table.relPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isExtra => $composableBuilder(
    column: $table.isExtra,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isWatched => $composableBuilder(
    column: $table.isWatched,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastPlayedAt => $composableBuilder(
    column: $table.lastPlayedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isMissing => $composableBuilder(
    column: $table.isMissing,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AnimeTableTableFilterComposer get animeId {
    final $$AnimeTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableFilterComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeTableTableOrderingComposer
    extends Composer<_$AppDatabase, $EpisodeTableTable> {
  $$EpisodeTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get groupKey => $composableBuilder(
    column: $table.groupKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relPath => $composableBuilder(
    column: $table.relPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isExtra => $composableBuilder(
    column: $table.isExtra,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isWatched => $composableBuilder(
    column: $table.isWatched,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastPlayedAt => $composableBuilder(
    column: $table.lastPlayedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isMissing => $composableBuilder(
    column: $table.isMissing,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AnimeTableTableOrderingComposer get animeId {
    final $$AnimeTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableOrderingComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $EpisodeTableTable> {
  $$EpisodeTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get groupKey =>
      $composableBuilder(column: $table.groupKey, builder: (column) => column);

  GeneratedColumn<String> get relPath =>
      $composableBuilder(column: $table.relPath, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<int> get fileSize =>
      $composableBuilder(column: $table.fileSize, builder: (column) => column);

  GeneratedColumn<double> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortIndex =>
      $composableBuilder(column: $table.sortIndex, builder: (column) => column);

  GeneratedColumn<bool> get isExtra =>
      $composableBuilder(column: $table.isExtra, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isWatched =>
      $composableBuilder(column: $table.isWatched, builder: (column) => column);

  GeneratedColumn<DateTime> get lastPlayedAt => $composableBuilder(
    column: $table.lastPlayedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isMissing =>
      $composableBuilder(column: $table.isMissing, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$AnimeTableTableAnnotationComposer get animeId {
    final $$AnimeTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableAnnotationComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EpisodeTableTable,
          EpisodeRecord,
          $$EpisodeTableTableFilterComposer,
          $$EpisodeTableTableOrderingComposer,
          $$EpisodeTableTableAnnotationComposer,
          $$EpisodeTableTableCreateCompanionBuilder,
          $$EpisodeTableTableUpdateCompanionBuilder,
          (EpisodeRecord, $$EpisodeTableTableReferences),
          EpisodeRecord,
          PrefetchHooks Function({bool animeId})
        > {
  $$EpisodeTableTableTableManager(_$AppDatabase db, $EpisodeTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EpisodeTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EpisodeTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EpisodeTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> animeId = const Value.absent(),
                Value<String> groupKey = const Value.absent(),
                Value<String> relPath = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<int> fileSize = const Value.absent(),
                Value<double?> episodeNumber = const Value.absent(),
                Value<int> sortIndex = const Value.absent(),
                Value<bool> isExtra = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<bool> isWatched = const Value.absent(),
                Value<DateTime?> lastPlayedAt = const Value.absent(),
                Value<bool> isMissing = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => EpisodeTableCompanion(
                id: id,
                animeId: animeId,
                groupKey: groupKey,
                relPath: relPath,
                fileName: fileName,
                fileSize: fileSize,
                episodeNumber: episodeNumber,
                sortIndex: sortIndex,
                isExtra: isExtra,
                durationMs: durationMs,
                positionMs: positionMs,
                isWatched: isWatched,
                lastPlayedAt: lastPlayedAt,
                isMissing: isMissing,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int animeId,
                Value<String> groupKey = const Value.absent(),
                required String relPath,
                required String fileName,
                Value<int> fileSize = const Value.absent(),
                Value<double?> episodeNumber = const Value.absent(),
                Value<int> sortIndex = const Value.absent(),
                Value<bool> isExtra = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<bool> isWatched = const Value.absent(),
                Value<DateTime?> lastPlayedAt = const Value.absent(),
                Value<bool> isMissing = const Value.absent(),
                required DateTime createdAt,
              }) => EpisodeTableCompanion.insert(
                id: id,
                animeId: animeId,
                groupKey: groupKey,
                relPath: relPath,
                fileName: fileName,
                fileSize: fileSize,
                episodeNumber: episodeNumber,
                sortIndex: sortIndex,
                isExtra: isExtra,
                durationMs: durationMs,
                positionMs: positionMs,
                isWatched: isWatched,
                lastPlayedAt: lastPlayedAt,
                isMissing: isMissing,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$EpisodeTableTable, EpisodeRecord>(table),
                  $$EpisodeTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (animeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.animeId,
                        referencedTable: $$EpisodeTableTableReferences
                            ._animeIdTable(db),
                        referencedColumn: $$EpisodeTableTableReferences
                            ._animeIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$EpisodeTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EpisodeTableTable,
      EpisodeRecord,
      $$EpisodeTableTableFilterComposer,
      $$EpisodeTableTableOrderingComposer,
      $$EpisodeTableTableAnnotationComposer,
      $$EpisodeTableTableCreateCompanionBuilder,
      $$EpisodeTableTableUpdateCompanionBuilder,
      (EpisodeRecord, $$EpisodeTableTableReferences),
      EpisodeRecord,
      PrefetchHooks Function({bool animeId})
    >;
typedef $$EpisodeGroupTableTableCreateCompanionBuilder =
    EpisodeGroupTableCompanion Function({
      required int animeId,
      required String groupKey,
      Value<String?> displayName,
      Value<int> sortOrder,
      Value<String?> thumbnailPath,
      Value<int> rowid,
    });
typedef $$EpisodeGroupTableTableUpdateCompanionBuilder =
    EpisodeGroupTableCompanion Function({
      Value<int> animeId,
      Value<String> groupKey,
      Value<String?> displayName,
      Value<int> sortOrder,
      Value<String?> thumbnailPath,
      Value<int> rowid,
    });

final class $$EpisodeGroupTableTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $EpisodeGroupTableTable,
          EpisodeGroupRecord
        > {
  $$EpisodeGroupTableTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AnimeTableTable _animeIdTable(_$AppDatabase db) =>
      db.animeTable.createAlias('episode_group__anime_id__anime__id');

  $$AnimeTableTableProcessedTableManager get animeId {
    final $_column = $_itemColumn<int>('anime_id')!;

    final manager = $$AnimeTableTableTableManager(
      $_db,
      $_db.animeTable,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_animeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$EpisodeGroupTableTableFilterComposer
    extends Composer<_$AppDatabase, $EpisodeGroupTableTable> {
  $$EpisodeGroupTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get groupKey => $composableBuilder(
    column: $table.groupKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnFilters(column),
  );

  $$AnimeTableTableFilterComposer get animeId {
    final $$AnimeTableTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableFilterComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeGroupTableTableOrderingComposer
    extends Composer<_$AppDatabase, $EpisodeGroupTableTable> {
  $$EpisodeGroupTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get groupKey => $composableBuilder(
    column: $table.groupKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnOrderings(column),
  );

  $$AnimeTableTableOrderingComposer get animeId {
    final $$AnimeTableTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableOrderingComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeGroupTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $EpisodeGroupTableTable> {
  $$EpisodeGroupTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get groupKey =>
      $composableBuilder(column: $table.groupKey, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => column,
  );

  $$AnimeTableTableAnnotationComposer get animeId {
    final $$AnimeTableTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.animeId,
      referencedTable: $db.animeTable,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnimeTableTableAnnotationComposer(
            $db: $db,
            $table: $db.animeTable,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EpisodeGroupTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EpisodeGroupTableTable,
          EpisodeGroupRecord,
          $$EpisodeGroupTableTableFilterComposer,
          $$EpisodeGroupTableTableOrderingComposer,
          $$EpisodeGroupTableTableAnnotationComposer,
          $$EpisodeGroupTableTableCreateCompanionBuilder,
          $$EpisodeGroupTableTableUpdateCompanionBuilder,
          (EpisodeGroupRecord, $$EpisodeGroupTableTableReferences),
          EpisodeGroupRecord,
          PrefetchHooks Function({bool animeId})
        > {
  $$EpisodeGroupTableTableTableManager(
    _$AppDatabase db,
    $EpisodeGroupTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EpisodeGroupTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EpisodeGroupTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EpisodeGroupTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> animeId = const Value.absent(),
                Value<String> groupKey = const Value.absent(),
                Value<String?> displayName = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EpisodeGroupTableCompanion(
                animeId: animeId,
                groupKey: groupKey,
                displayName: displayName,
                sortOrder: sortOrder,
                thumbnailPath: thumbnailPath,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int animeId,
                required String groupKey,
                Value<String?> displayName = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EpisodeGroupTableCompanion.insert(
                animeId: animeId,
                groupKey: groupKey,
                displayName: displayName,
                sortOrder: sortOrder,
                thumbnailPath: thumbnailPath,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$EpisodeGroupTableTable, EpisodeGroupRecord>(
                    table,
                  ),
                  $$EpisodeGroupTableTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({animeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (animeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.animeId,
                        referencedTable: $$EpisodeGroupTableTableReferences
                            ._animeIdTable(db),
                        referencedColumn: $$EpisodeGroupTableTableReferences
                            ._animeIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$EpisodeGroupTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EpisodeGroupTableTable,
      EpisodeGroupRecord,
      $$EpisodeGroupTableTableFilterComposer,
      $$EpisodeGroupTableTableOrderingComposer,
      $$EpisodeGroupTableTableAnnotationComposer,
      $$EpisodeGroupTableTableCreateCompanionBuilder,
      $$EpisodeGroupTableTableUpdateCompanionBuilder,
      (EpisodeGroupRecord, $$EpisodeGroupTableTableReferences),
      EpisodeGroupRecord,
      PrefetchHooks Function({bool animeId})
    >;
typedef $$SettingTableTableCreateCompanionBuilder =
    SettingTableCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$SettingTableTableUpdateCompanionBuilder =
    SettingTableCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$SettingTableTableFilterComposer
    extends Composer<_$AppDatabase, $SettingTableTable> {
  $$SettingTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingTableTableOrderingComposer
    extends Composer<_$AppDatabase, $SettingTableTable> {
  $$SettingTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $SettingTableTable> {
  $$SettingTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SettingTableTable,
          SettingEntry,
          $$SettingTableTableFilterComposer,
          $$SettingTableTableOrderingComposer,
          $$SettingTableTableAnnotationComposer,
          $$SettingTableTableCreateCompanionBuilder,
          $$SettingTableTableUpdateCompanionBuilder,
          (
            SettingEntry,
            BaseReferences<_$AppDatabase, $SettingTableTable, SettingEntry>,
          ),
          SettingEntry,
          PrefetchHooks Function()
        > {
  $$SettingTableTableTableManager(_$AppDatabase db, $SettingTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SettingTableCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => SettingTableCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingTableTable, SettingEntry>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SettingTableTable,
                    SettingEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SettingTableTable,
      SettingEntry,
      $$SettingTableTableFilterComposer,
      $$SettingTableTableOrderingComposer,
      $$SettingTableTableAnnotationComposer,
      $$SettingTableTableCreateCompanionBuilder,
      $$SettingTableTableUpdateCompanionBuilder,
      (
        SettingEntry,
        BaseReferences<_$AppDatabase, $SettingTableTable, SettingEntry>,
      ),
      SettingEntry,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$AnimeTableTableTableManager get animeTable =>
      $$AnimeTableTableTableManager(_db, _db.animeTable);
  $$CategoryTableTableTableManager get categoryTable =>
      $$CategoryTableTableTableManager(_db, _db.categoryTable);
  $$AnimeCategoryTableTableTableManager get animeCategoryTable =>
      $$AnimeCategoryTableTableTableManager(_db, _db.animeCategoryTable);
  $$HomeTabTableTableTableManager get homeTabTable =>
      $$HomeTabTableTableTableManager(_db, _db.homeTabTable);
  $$AnimeHomeTabTableTableTableManager get animeHomeTabTable =>
      $$AnimeHomeTabTableTableTableManager(_db, _db.animeHomeTabTable);
  $$EpisodeTableTableTableManager get episodeTable =>
      $$EpisodeTableTableTableManager(_db, _db.episodeTable);
  $$EpisodeGroupTableTableTableManager get episodeGroupTable =>
      $$EpisodeGroupTableTableTableManager(_db, _db.episodeGroupTable);
  $$SettingTableTableTableManager get settingTable =>
      $$SettingTableTableTableManager(_db, _db.settingTable);
}
