import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Anime library page (catalogue arrives later).
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Anime')),
      body: const EmptyState(
        icon: Icons.video_library_outlined,
        title: 'Your library is empty',
        message: 'Anime you add will appear here once the library is built.',
      ),
    );
  }
}
