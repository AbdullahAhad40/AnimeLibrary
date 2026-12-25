import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_layout.dart';

/// Shared presentational shell for bulk-selection action bars.
///
/// Renders the selected count and a horizontally scrollable row of action
/// widgets. Page-specific bars supply their own keys, labels, and callbacks.
class AnimeSelectionBar extends StatelessWidget {
  const AnimeSelectionBar({
    super.key,
    required this.countKey,
    required this.selectedCount,
    required this.actions,
  });

  final Key countKey;
  final int selectedCount;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        0,
        AppLayout.pagePadding,
        8,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '$selectedCount selected',
                key: countKey,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(width: 16),
              for (var index = 0; index < actions.length; index++) ...[
                if (index > 0) const SizedBox(width: 8),
                actions[index],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
