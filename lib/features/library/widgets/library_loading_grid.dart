import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_layout.dart';

/// Shared grid metrics for the library poster grid and its loading skeleton.
const SliverGridDelegateWithMaxCrossAxisExtent libraryGridDelegate =
    SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 200,
      crossAxisSpacing: 16,
      mainAxisSpacing: 20,
      childAspectRatio: 2 / 3,
    );

/// Static poster-shaped skeleton shown while library records load.
class LibraryLoadingGrid extends StatelessWidget {
  const LibraryLoadingGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GridView.builder(
      key: const Key('library-loading-grid'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        20,
        AppLayout.pagePadding,
        96,
      ),
      gridDelegate: libraryGridDelegate,
      itemCount: 12,
      itemBuilder: (context, index) => DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
