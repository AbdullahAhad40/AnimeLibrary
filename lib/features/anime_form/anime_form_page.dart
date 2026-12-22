import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/router/app_router.dart';
import '../../core/services/file_picker_service.dart';
import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_theme_extensions.dart';
import '../../data/db/database.dart' show AnimeRecord;
import '../../data/db/tables.dart';
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../shared/widgets/empty_state.dart';
import '../scanning/anime_scan_controller.dart';
import 'anime_form_data.dart';
import 'widgets/category_selection_field.dart';
import 'widgets/poster_picker_field.dart';

/// Full-page form for registering a new anime or editing an existing record.
class AnimeFormPage extends ConsumerStatefulWidget {
  const AnimeFormPage.create({super.key}) : animeId = null;

  const AnimeFormPage.edit({super.key, required int this.animeId});

  final int? animeId;

  bool get isEdit => animeId != null;

  @override
  ConsumerState<AnimeFormPage> createState() => _AnimeFormPageState();
}

class _AnimeFormPageState extends ConsumerState<AnimeFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _folderController = TextEditingController();
  final _episodeCurrentController = TextEditingController();
  final _episodeTotalController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _watchStatus = WatchStatusValues.none;
  bool _isFavorite = false;
  Set<int> _selectedCategoryIds = <int>{};
  String? _existingThumbnailPath;
  String? _newPosterSourcePath;
  bool _removeExistingPoster = false;
  bool _isLoading = false;
  String? _loadError;
  bool _notFound = false;
  bool _isSaving = false;
  AnimeRecord? _duplicateMatch;
  int _duplicateCheckSequence = 0;

  @override
  void initState() {
    super.initState();
    _folderController.addListener(_onFolderChanged);
    if (widget.isEdit) {
      _isLoading = true;
      unawaited(_loadAnime());
    }
  }

  @override
  void dispose() {
    _folderController.removeListener(_onFolderChanged);
    _titleController.dispose();
    _folderController.dispose();
    _episodeCurrentController.dispose();
    _episodeTotalController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onFolderChanged() {
    unawaited(_checkDuplicateFolder());
  }

  Future<void> _checkDuplicateFolder() async {
    final sequence = ++_duplicateCheckSequence;
    final path = _folderController.text.trim();
    AnimeRecord? match;
    if (path.isNotEmpty && p.isAbsolute(path)) {
      final animeId = widget.animeId;
      try {
        match = await ref
            .read(animeManagementServiceProvider)
            .findDuplicateFolder(
              path,
              excludingAnimeId: animeId != null && animeId > 0 ? animeId : null,
            );
      } catch (_) {
        match = null;
      }
    }
    if (!mounted || sequence != _duplicateCheckSequence) {
      return;
    }
    setState(() {
      _duplicateMatch = match;
    });
  }

  Future<void> _loadAnime() async {
    final animeId = widget.animeId;
    if (animeId == null) {
      return;
    }
    if (!_isLoading && mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
        _notFound = false;
      });
    }
    if (animeId <= 0) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _notFound = true;
        });
      }
      return;
    }

    try {
      final repository = ref.read(animeRepositoryProvider);
      final anime = await repository.getAnimeById(animeId);
      if (!mounted) {
        return;
      }
      if (anime == null) {
        setState(() {
          _isLoading = false;
          _notFound = true;
        });
        return;
      }
      final categories = await repository.getCategoriesForAnime(animeId);
      if (!mounted) {
        return;
      }

      _titleController.text = anime.title;
      _folderController.text = anime.folderPath;
      _episodeCurrentController.text = anime.episodeCurrent?.toString() ?? '';
      _episodeTotalController.text = anime.episodeTotal?.toString() ?? '';
      _descriptionController.text = anime.description ?? '';
      setState(() {
        _watchStatus = WatchStatusValues.all.contains(anime.watchStatus)
            ? anime.watchStatus
            : WatchStatusValues.none;
        _isFavorite = anime.isFavorite;
        _selectedCategoryIds = {for (final category in categories) category.id};
        _existingThumbnailPath = anime.thumbnailPath;
        _newPosterSourcePath = null;
        _removeExistingPoster = false;
        _isLoading = false;
        _loadError = null;
        _notFound = false;
      });
      unawaited(_checkDuplicateFolder());
    } on RepositoryException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        if (error is AnimeNotFoundException) {
          _notFound = true;
        } else {
          _loadError = error.message;
        }
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = 'Could not load the anime record. Please try again.';
      });
    }
  }

  void _leave({bool saved = false}) {
    if (context.canPop()) {
      context.pop(saved);
    } else {
      context.go(AppRoutes.anime);
    }
  }

  Future<void> _browseFolder() async {
    try {
      final selected = await ref
          .read(animeFilePickerProvider)
          .pickDirectory(
            title: 'Select anime folder',
            initialDirectory: _initialDirectory(),
          );
      if (!mounted || selected == null) {
        return;
      }
      _folderController.text = selected;
      _folderController.selection = TextSelection.collapsed(
        offset: selected.length,
      );
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open the folder picker. Please try again.');
      }
    }
  }

  Future<void> _choosePoster() async {
    try {
      final selected = await ref
          .read(animeFilePickerProvider)
          .pickImageFile(
            title: 'Select poster image',
            initialDirectory: _initialDirectory(),
          );
      if (!mounted || selected == null) {
        return;
      }
      final validationError = validatePosterSelection(selected);
      if (validationError != null) {
        _showMessage(validationError);
        return;
      }
      setState(() {
        _newPosterSourcePath = selected;
        _removeExistingPoster = false;
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open the image picker. Please try again.');
      }
    }
  }

  void _removePoster() {
    setState(() {
      _newPosterSourcePath = null;
      if (_existingThumbnailPath != null) {
        _removeExistingPoster = true;
      }
    });
  }

  Future<void> _save() async {
    if (_isSaving) {
      return;
    }
    FocusScope.of(context).unfocus();
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    final hasNewPoster = _newPosterSourcePath != null;
    final draft = AnimeFormData(
      title: _titleController.text,
      folderPath: _folderController.text,
      description: _descriptionController.text,
      episodeCurrent: parseEpisodeCount(_episodeCurrentController.text),
      episodeTotal: parseEpisodeCount(_episodeTotalController.text),
      watchStatus: _watchStatus,
      isFavorite: _isFavorite,
      categoryIds: _selectedCategoryIds.toList()..sort(),
      newPosterSourcePath: _newPosterSourcePath,
      removePoster: _removeExistingPoster && !hasNewPoster,
    );

    setState(() {
      _isSaving = true;
    });

    try {
      final service = ref.read(animeManagementServiceProvider);
      final saved = widget.isEdit
          ? await service.updateAnime(
              animeId: widget.animeId!,
              input: draft.toSaveInput(),
            )
          : await service.createAnime(draft.toSaveInput());
      if (!mounted) {
        return;
      }
      unawaited(
        ref
            .read(animeScanControllerProvider.notifier)
            .requestScan(animeId: saved.id, folderPath: saved.folderPath),
      );
      _leave(saved: true);
    } on RepositoryException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      _showMessage(
        widget.isEdit
            ? 'Could not update the anime. Please try again.'
            : 'Could not save the anime. Please try again.',
      );
    }
  }

  String? _initialDirectory() {
    final folder = _folderController.text.trim();
    if (folder.isEmpty || !p.isAbsolute(folder)) {
      return null;
    }
    try {
      if (Directory(folder).existsSync()) {
        return folder;
      }
    } catch (_) {
      // Fall through to the default picker location.
    }
    return null;
  }

  String? _resolveExistingPosterFile(StoragePaths storagePaths) {
    if (_removeExistingPoster) {
      return null;
    }
    final stored = _existingThumbnailPath;
    if (stored == null) {
      return null;
    }
    try {
      return storagePaths.thumbnailFilePath(stored);
    } on StorageException {
      return null;
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final pageTitle = widget.isEdit ? 'Edit anime' : 'Add anime';

    if (widget.isEdit && _isLoading) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _leave()),
          title: Text(pageTitle),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (widget.isEdit && _notFound) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _leave()),
          title: Text(pageTitle),
        ),
        body: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Anime not found',
          message: 'This anime may have been removed from your library.',
          action: FilledButton(
            key: const Key('not-found-back-button'),
            onPressed: () => _leave(),
            child: const Text('Back to Anime'),
          ),
        ),
      );
    }
    if (widget.isEdit && _loadError != null) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _leave()),
          title: Text(pageTitle),
        ),
        body: EmptyState(
          icon: Icons.error_outline,
          title: 'Could not load anime',
          message: _loadError!,
          action: FilledButton(
            onPressed: _loadAnime,
            child: const Text('Try again'),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final warningColors = theme.extension<AppWarningColors>();
    final storagePaths = ref.watch(storagePathsProvider);
    final existingPosterFile = _resolveExistingPosterFile(storagePaths);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _isSaving ? null : () => _leave()),
        title: Text(pageTitle),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Form(
              key: _formKey,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('anime-title-field'),
                        controller: _titleController,
                        enabled: !_isSaving,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          border: OutlineInputBorder(),
                        ),
                        validator: validateAnimeTitle,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: const Key('anime-folder-field'),
                              controller: _folderController,
                              enabled: !_isSaving,
                              decoration: const InputDecoration(
                                labelText: 'Folder path',
                                border: OutlineInputBorder(),
                              ),
                              validator: validateAnimeFolder,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: OutlinedButton.icon(
                              key: const Key('browse-folder-button'),
                              onPressed: _isSaving ? null : _browseFolder,
                              icon: const Icon(Icons.folder_open_outlined),
                              label: const Text('Browse'),
                            ),
                          ),
                        ],
                      ),
                      if (_duplicateMatch != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('duplicate-folder-warning'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                warningColors?.warningContainer ??
                                colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color:
                                    warningColors?.onWarningContainer ??
                                    colorScheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'This folder is already linked to '
                                  '"${_duplicateMatch!.title}". You can '
                                  'still save.',
                                  style: TextStyle(
                                    color:
                                        warningColors?.onWarningContainer ??
                                        colorScheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      PosterPickerField(
                        existingFilePath: existingPosterFile,
                        newSourcePath: _newPosterSourcePath,
                        enabled: !_isSaving,
                        onChoose: _choosePoster,
                        onRemove: _removePoster,
                      ),
                      const SizedBox(height: 20),
                      CategorySelectionField(
                        selectedCategoryIds: _selectedCategoryIds,
                        enabled: !_isSaving,
                        onChanged: (ids) {
                          setState(() {
                            _selectedCategoryIds = ids;
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      Text('Watch status', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SegmentedButton<String>(
                          key: const Key('watch-status-selector'),
                          segments: const [
                            ButtonSegment(
                              value: WatchStatusValues.none,
                              label: Text('None'),
                            ),
                            ButtonSegment(
                              value: WatchStatusValues.watching,
                              label: Text('Watching'),
                            ),
                            ButtonSegment(
                              value: WatchStatusValues.completed,
                              label: Text('Completed'),
                            ),
                            ButtonSegment(
                              value: WatchStatusValues.dropped,
                              label: Text('Dropped'),
                            ),
                          ],
                          selected: {_watchStatus},
                          onSelectionChanged: _isSaving
                              ? null
                              : (selection) {
                                  setState(() {
                                    _watchStatus = selection.first;
                                  });
                                },
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: const Key('episode-current-field'),
                              controller: _episodeCurrentController,
                              enabled: !_isSaving,
                              decoration: const InputDecoration(
                                labelText: 'Current episode',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType: TextInputType.number,
                              validator: validateEpisodeCount,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              key: const Key('episode-total-field'),
                              controller: _episodeTotalController,
                              enabled: !_isSaving,
                              decoration: const InputDecoration(
                                labelText: 'Total episodes',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType: TextInputType.number,
                              validator: validateEpisodeCount,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('anime-description-field'),
                        controller: _descriptionController,
                        enabled: !_isSaving,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                        minLines: 3,
                        maxLines: 6,
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        key: const Key('favourite-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Favourite'),
                        subtitle: const Text(
                          'Show this anime in your favourites.',
                        ),
                        value: _isFavorite,
                        onChanged: _isSaving
                            ? null
                            : (value) {
                                setState(() {
                                  _isFavorite = value;
                                });
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('cancel-anime-button'),
              onPressed: _isSaving ? null : () => _leave(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              key: const Key('save-anime-button'),
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
