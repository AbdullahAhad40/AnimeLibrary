import 'package:material_ui/material_ui.dart';

/// Compact brand mark used in the navigation sidebar.
///
/// Collapsed sidebars show only the icon; expanded sidebars show the icon
/// followed by the application name.
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({super.key, this.extended = false});

  static const String iconAsset = 'assets/branding/anime_library_icon.png';
  static const String logoAsset = 'assets/branding/anime_library_logo.png';

  final bool extended;

  @override
  Widget build(BuildContext context) {
    final icon = Image.asset(
      iconAsset,
      width: 32,
      height: 32,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Anime Library',
    );
    if (!extended) {
      return icon;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            'Anime Library',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Full rasterized logo, used where it fits naturally (such as the Home
/// placeholder).
class AppFullLogo extends StatelessWidget {
  const AppFullLogo({super.key, this.width = 220});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AppBrandMark.logoAsset,
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Anime Library',
    );
  }
}
