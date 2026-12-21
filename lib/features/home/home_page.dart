import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/app_brand_mark.dart';
import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Home page (favourites and custom tabs arrive later).
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: const Column(
        children: [
          SizedBox(height: 24),
          AppFullLogo(),
          Expanded(
            child: EmptyState(
              icon: Icons.home_outlined,
              title: 'No favourites yet',
              message: 'Favourites and custom tabs will appear here in a later phase.',
            ),
          ),
        ],
      ),
    );
  }
}
