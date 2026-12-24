import 'package:material_ui/material_ui.dart';

/// Shared spacing, width and breakpoint tokens used across desktop pages so
/// padding and content widths stay consistent.
abstract final class AppLayout {
  static const double pagePadding = 24;
  static const double sectionGap = 24;
  static const double groupGap = 16;
  static const double itemGap = 12;

  /// Centred maximum widths for different page types.
  static const double maxListWidth = 840;
  static const double maxFormWidth = 840;
  static const double maxContentWidth = 1280;
  static const double maxStatsWidth = 1200;
  static const double maxDetailWidth = 1600;

  /// Layout breakpoints in logical pixels.
  static const double narrowBreakpoint = 720;
  static const double wideBreakpoint = 1000;
  static const double expandedBreakpoint = 1320;

  static const EdgeInsets pageInsets = EdgeInsets.all(pagePadding);

  static EdgeInsets pageInsetsWithBottom(double bottom) {
    return EdgeInsets.fromLTRB(pagePadding, pagePadding, pagePadding, bottom);
  }

  static const EdgeInsets horizontalPageInsets = EdgeInsets.symmetric(
    horizontal: pagePadding,
  );
}

/// Consistent section heading with an optional supporting caption.
class PageSectionHeader extends StatelessWidget {
  const PageSectionHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
