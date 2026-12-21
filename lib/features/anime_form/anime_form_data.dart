import 'dart:io';

import 'package:path/path.dart' as p;

import '../../data/services/anime_management_service.dart';

/// Normalized form draft built by the Add/Edit anime page.
class AnimeFormData {
  const AnimeFormData({
    required this.title,
    required this.folderPath,
    required this.description,
    required this.episodeCurrent,
    required this.episodeTotal,
    required this.watchStatus,
    required this.isFavorite,
    required this.categoryIds,
    required this.newPosterSourcePath,
    required this.removePoster,
  });

  final String title;
  final String folderPath;
  final String? description;
  final int? episodeCurrent;
  final int? episodeTotal;
  final String watchStatus;
  final bool isFavorite;
  final List<int> categoryIds;
  final String? newPosterSourcePath;
  final bool removePoster;

  AnimeSaveInput toSaveInput() {
    final source = newPosterSourcePath?.trim();
    final hasNewPoster = source != null && source.isNotEmpty;
    return AnimeSaveInput(
      title: title.trim(),
      folderPath: folderPath.trim(),
      description: normalizeOptionalText(description),
      episodeCurrent: episodeCurrent,
      episodeTotal: episodeTotal,
      watchStatus: watchStatus,
      isFavorite: isFavorite,
      categoryIds: categoryIds.toSet().toList()..sort(),
      newPosterSourcePath: hasNewPoster ? source : null,
      removePoster: removePoster && !hasNewPoster,
    );
  }
}

String? validateAnimeTitle(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Enter an anime title.';
  }
  return null;
}

String? validateAnimeFolder(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Choose an anime folder.';
  }
  if (!p.isAbsolute(trimmed)) {
    return 'Enter an absolute folder path.';
  }
  try {
    if (!Directory(trimmed).existsSync()) {
      return 'The selected anime folder does not exist.';
    }
  } catch (_) {
    return 'The selected anime folder does not exist.';
  }
  return null;
}

String? validateEpisodeCount(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return null;
  }
  final parsed = int.tryParse(trimmed);
  if (parsed == null || parsed < 0) {
    return 'Enter a whole number of 0 or more.';
  }
  return null;
}

int? parseEpisodeCount(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return null;
  }
  return int.tryParse(trimmed);
}

String? normalizeOptionalText(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

bool isSupportedPosterExtension(String path) {
  final trimmed = path.trim();
  final extension = p.extension(trimmed);
  if (!extension.startsWith('.')) {
    return false;
  }
  return const [
    'jpg',
    'jpeg',
    'png',
    'webp',
  ].contains(extension.substring(1).toLowerCase());
}

/// Validates a picker result before staging it as the new poster source.
String? validatePosterSelection(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) {
    return 'Choose a poster image.';
  }
  if (!isSupportedPosterExtension(trimmed)) {
    return 'Poster images must be JPG, JPEG, PNG, or WebP files.';
  }
  try {
    if (!File(trimmed).existsSync()) {
      return 'The selected poster image could not be found.';
    }
  } catch (_) {
    return 'The selected poster image could not be found.';
  }
  return null;
}
