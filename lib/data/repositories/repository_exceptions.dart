/// Base class for expected errors raised by the repository layer.
///
/// Presentation code can catch [RepositoryException] and show [message]
/// without depending on Drift or SQLite error types.
class RepositoryException implements Exception {
  const RepositoryException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

class ValidationException extends RepositoryException {
  const ValidationException(super.message);
}

class DuplicateCategoryNameException extends RepositoryException {
  DuplicateCategoryNameException(this.name)
    : super('A category named "$name" already exists.');

  final String name;
}

class CategoryNotFoundException extends RepositoryException {
  CategoryNotFoundException(this.categoryId)
    : super('The selected category no longer exists.');

  final int categoryId;
}

class AnimeNotFoundException extends RepositoryException {
  AnimeNotFoundException(this.animeId)
    : super('The selected anime no longer exists.');

  final int animeId;
}

class EpisodeNotFoundException extends RepositoryException {
  EpisodeNotFoundException(this.episodeId)
    : super('The selected episode no longer exists.');

  final int episodeId;
}

class DuplicateHomeCollectionNameException extends RepositoryException {
  DuplicateHomeCollectionNameException(this.name)
    : super('A collection named "$name" already exists.');

  final String name;
}

class HomeCollectionNotFoundException extends RepositoryException {
  HomeCollectionNotFoundException(this.collectionId)
    : super('The selected collection no longer exists.');

  final int collectionId;
}

/// A storage/database operation failed unexpectedly.
class PersistenceException extends RepositoryException {
  const PersistenceException(super.message, {super.cause});
}
