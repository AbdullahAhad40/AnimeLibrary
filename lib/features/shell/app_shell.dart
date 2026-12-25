import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/selection/anime_selection.dart';
import '../../shared/widgets/app_brand_mark.dart';

/// Application shell with a collapsible [NavigationRail] and the active branch.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _isExtended = false;

  void _toggleExtended() {
    setState(() {
      _isExtended = !_isExtended;
    });
  }

  void _onDestinationSelected(int index) {
    // Both pages stay mounted in the indexed stack, so any active selection
    // must be cleared explicitly when the sidebar destination changes.
    ref.read(homeSelectionProvider.notifier).exitSelection();
    ref.read(librarySelectionProvider.notifier).exitSelection();
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: _isExtended,
            minExtendedWidth: 210,
            backgroundColor: colorScheme.surfaceContainerLow,
            selectedIndex: widget.navigationShell.currentIndex,
            onDestinationSelected: _onDestinationSelected,
            labelType: _isExtended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isExtended)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: AppBrandMark(extended: true),
                    )
                  else
                    const AppBrandMark(),
                  IconButton(
                    tooltip: _isExtended
                        ? 'Collapse navigation'
                        : 'Expand navigation',
                    icon: Icon(
                      _isExtended
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                    ),
                    onPressed: _toggleExtended,
                  ),
                ],
              ),
            ),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: Text('Home'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.video_library_outlined),
                selectedIcon: Icon(Icons.video_library_rounded),
                label: Text('Anime'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.more_horiz_outlined),
                selectedIcon: Icon(Icons.more_horiz_rounded),
                label: Text('More'),
              ),
            ],
          ),
          const VerticalDivider(),
          Expanded(child: widget.navigationShell),
        ],
      ),
    );
  }
}
