import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_layout.dart';

/// Visual emphasis of a selection-bar action.
enum AnimeSelectionActionEmphasis { tonal, outlined, text }

/// Visual tone of a selection-bar action.
enum AnimeSelectionActionTone { normal, destructive }

/// Structured description of one bulk-selection action.
///
/// Page-specific bars keep their own keys, labels, callbacks, enabled rules,
/// and ordering; [AnimeSelectionBar] renders them responsively.
class AnimeSelectionAction {
  const AnimeSelectionAction({
    required this.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.isEnabled = true,
    this.emphasis = AnimeSelectionActionEmphasis.outlined,
    this.tone = AnimeSelectionActionTone.normal,
  });

  final Key key;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isEnabled;
  final AnimeSelectionActionEmphasis emphasis;
  final AnimeSelectionActionTone tone;
}

/// Shared presentational shell for bulk-selection action bars.
///
/// At widths of [AppLayout.narrowBreakpoint] (720) or greater it shows the
/// selected count followed by wrapping icon-plus-label buttons. Below that
/// width it shows the count plus compact icon buttons with tooltips and
/// accessible semantics. There is no horizontal scrolling at either width.
class AnimeSelectionBar extends StatelessWidget {
  const AnimeSelectionBar({
    super.key,
    required this.countKey,
    required this.selectedCount,
    required this.actions,
  });

  final Key countKey;
  final int selectedCount;
  final List<AnimeSelectionAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppLayout.narrowBreakpoint;
        final countText = Text(
          '$selectedCount selected',
          key: countKey,
          style: theme.textTheme.titleSmall,
        );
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
            child: isWide
                ? _buildWideLayout(countText, colorScheme)
                : _buildCompactLayout(countText, colorScheme),
          ),
        );
      },
    );
  }

  Widget _buildWideLayout(Text countText, ColorScheme colorScheme) {
    return Row(
      children: [
        countText,
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final action in actions)
                _buildWideButton(action, colorScheme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompactLayout(Text countText, ColorScheme colorScheme) {
    return Row(
      children: [
        countText,
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final action in actions)
                _buildCompactButton(action, colorScheme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWideButton(
    AnimeSelectionAction action,
    ColorScheme colorScheme,
  ) {
    final onPressed = action.isEnabled ? action.onPressed : null;
    final destructive = action.tone == AnimeSelectionActionTone.destructive;
    final icon = Icon(action.icon, size: 18);
    final label = Text(action.label);
    return switch (action.emphasis) {
      AnimeSelectionActionEmphasis.tonal => FilledButton.tonalIcon(
        key: action.key,
        onPressed: onPressed,
        icon: icon,
        label: label,
        style: destructive
            ? FilledButton.styleFrom(foregroundColor: colorScheme.error)
            : null,
      ),
      AnimeSelectionActionEmphasis.outlined => OutlinedButton.icon(
        key: action.key,
        onPressed: onPressed,
        icon: icon,
        label: label,
        style: destructive
            ? OutlinedButton.styleFrom(foregroundColor: colorScheme.error)
            : null,
      ),
      AnimeSelectionActionEmphasis.text => TextButton.icon(
        key: action.key,
        onPressed: onPressed,
        icon: icon,
        label: label,
      ),
    };
  }

  Widget _buildCompactButton(
    AnimeSelectionAction action,
    ColorScheme colorScheme,
  ) {
    final onPressed = action.isEnabled ? action.onPressed : null;
    final destructive = action.tone == AnimeSelectionActionTone.destructive;
    final foreground = destructive && action.isEnabled
        ? colorScheme.error
        : null;
    final icon = Icon(action.icon, semanticLabel: action.label);
    return switch (action.emphasis) {
      AnimeSelectionActionEmphasis.tonal => IconButton.filledTonal(
        key: action.key,
        tooltip: action.label,
        onPressed: onPressed,
        color: foreground,
        icon: icon,
      ),
      AnimeSelectionActionEmphasis.outlined => IconButton.outlined(
        key: action.key,
        tooltip: action.label,
        onPressed: onPressed,
        color: foreground,
        icon: icon,
      ),
      AnimeSelectionActionEmphasis.text => IconButton(
        key: action.key,
        tooltip: action.label,
        onPressed: onPressed,
        color: foreground,
        icon: icon,
      ),
    };
  }
}
