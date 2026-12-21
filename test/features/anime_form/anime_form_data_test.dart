import 'package:anime_library/features/anime_form/anime_form_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_storage.dart';

void main() {
  late TestStorageFixture fixture;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_form_data_test_');
  });

  tearDown(() {
    fixture.dispose();
  });

  test('validateAnimeTitle rejects blank values and accepts trimmed text', () {
    expect(validateAnimeTitle(null), 'Enter an anime title.');
    expect(validateAnimeTitle(''), 'Enter an anime title.');
    expect(validateAnimeTitle('   '), 'Enter an anime title.');
    expect(validateAnimeTitle('  Frieren  '), isNull);
  });

  test('validateAnimeFolder checks presence, absoluteness, and existence', () {
    expect(validateAnimeFolder(null), 'Choose an anime folder.');
    expect(validateAnimeFolder('  '), 'Choose an anime folder.');
    expect(
      validateAnimeFolder('relative/folder'),
      'Enter an absolute folder path.',
    );
    final missing = p.join(fixture.rootDirectory.path, 'missing-folder');
    expect(
      validateAnimeFolder(missing),
      'The selected anime folder does not exist.',
    );
    final file = fixture.writeFile('not-a-folder.txt', [1]);
    expect(
      validateAnimeFolder(file.path),
      'The selected anime folder does not exist.',
    );
    final folder = fixture.createAnimeFolder('Existing');
    expect(validateAnimeFolder('  ${folder.path}  '), isNull);
  });

  test('validateEpisodeCount accepts empty and non-negative integers', () {
    expect(validateEpisodeCount(null), isNull);
    expect(validateEpisodeCount(''), isNull);
    expect(validateEpisodeCount('   '), isNull);
    expect(validateEpisodeCount('0'), isNull);
    expect(validateEpisodeCount(' 12 '), isNull);
    expect(validateEpisodeCount('-1'), 'Enter a whole number of 0 or more.');
    expect(validateEpisodeCount('2.5'), 'Enter a whole number of 0 or more.');
    expect(validateEpisodeCount('abc'), 'Enter a whole number of 0 or more.');
    expect(parseEpisodeCount(null), isNull);
    expect(parseEpisodeCount('  '), isNull);
    expect(parseEpisodeCount(' 12 '), 12);
    expect(parseEpisodeCount('0'), 0);
    expect(parseEpisodeCount('abc'), isNull);
  });

  test('normalizeOptionalText trims and maps blanks to null', () {
    expect(normalizeOptionalText(null), isNull);
    expect(normalizeOptionalText('   '), isNull);
    expect(normalizeOptionalText('  A description  '), 'A description');
  });

  test('poster extension and selection validation', () {
    expect(isSupportedPosterExtension('cover.JPG'), isTrue);
    expect(isSupportedPosterExtension('cover.jpeg'), isTrue);
    expect(isSupportedPosterExtension('cover.PnG'), isTrue);
    expect(isSupportedPosterExtension('cover.webp'), isTrue);
    expect(isSupportedPosterExtension('cover.gif'), isFalse);
    expect(isSupportedPosterExtension('cover'), isFalse);
    expect(isSupportedPosterExtension('  '), isFalse);

    expect(validatePosterSelection('   '), 'Choose a poster image.');
    expect(
      validatePosterSelection(p.join(fixture.rootDirectory.path, 'a.gif')),
      'Poster images must be JPG, JPEG, PNG, or WebP files.',
    );
    final missing = p.join(fixture.rootDirectory.path, 'missing.png');
    expect(
      validatePosterSelection(missing),
      'The selected poster image could not be found.',
    );
    final poster = fixture.writeTinyPng('sources/poster.PNG');
    expect(validatePosterSelection(poster.path), isNull);
  });

  test('AnimeFormData normalizes values into a save input', () {
    final data = AnimeFormData(
      title: '  Frieren  ',
      folderPath: '  C:\\Anime\\Frieren  ',
      description: '   ',
      episodeCurrent: 12,
      episodeTotal: 5,
      watchStatus: 'watching',
      isFavorite: true,
      categoryIds: const [3, 1, 3],
      newPosterSourcePath: '  C:\\Images\\cover.png  ',
      removePoster: true,
    );

    final input = data.toSaveInput();
    expect(input.title, 'Frieren');
    expect(input.folderPath, r'C:\Anime\Frieren');
    expect(input.description, isNull);
    expect(input.episodeCurrent, 12);
    expect(input.episodeTotal, 5);
    expect(input.watchStatus, 'watching');
    expect(input.isFavorite, isTrue);
    expect(input.categoryIds, [1, 3]);
    expect(input.newPosterSourcePath, r'C:\Images\cover.png');
    expect(input.removePoster, isFalse);

    final noPoster = AnimeFormData(
      title: 'Show',
      folderPath: r'C:\Anime\Show',
      description: '  Kept description ',
      episodeCurrent: null,
      episodeTotal: null,
      watchStatus: 'none',
      isFavorite: false,
      categoryIds: const [],
      newPosterSourcePath: '   ',
      removePoster: true,
    ).toSaveInput();
    expect(noPoster.description, 'Kept description');
    expect(noPoster.newPosterSourcePath, isNull);
    expect(noPoster.removePoster, isTrue);
  });
}
