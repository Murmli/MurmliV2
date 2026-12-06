import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/themes/lists/menu_list_tile_theme.dart';
import '../icon_tile.dart';

enum ListEntryVariant {
  standard(tileTone: IconTileTone.brand, checkIconSize: 24),
  menu(tileTone: IconTileTone.neutral, checkIconSize: 22, subtitleMaxLines: 1);

  const ListEntryVariant({
    required this.tileTone,
    required this.checkIconSize,
    this.subtitleMaxLines,
  });

  final IconTileTone tileTone;
  final double checkIconSize;
  final int? subtitleMaxLines;
}

class ListEntry extends StatelessWidget {
  const ListEntry({
    required this.icon,
    required this.title,
    this.variant = ListEntryVariant.standard,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.isEnabled = true,
    this.isSelected = false,
    this.isDestructive = false,
    this.isExpanded,
    this.semanticsValue,
    super.key,
  });

  final IconData icon;
  final String title;
  final ListEntryVariant variant;
  final String? subtitle;
  final Widget? trailing;

  /// An entry without [onTap] is static: it keeps its normal colors and is no
  /// button in the semantics.
  final VoidCallback? onTap;
  final bool isEnabled;
  final bool isSelected;
  final bool isDestructive;

  /// Non-null marks the entry as expandable in the given state. The entry
  /// draws no arrow, the caller passes it as [trailing].
  final bool? isExpanded;
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final titleColor = !isEnabled
        ? colors.inkTertiary
        : isDestructive
        ? colors.categoryRed
        : null;
    final subtitle = this.subtitle;
    Widget tile = ListTile(
      leading: IconTile(
        icon: icon,
        tone: isDestructive ? IconTileTone.destructive : variant.tileTone,
      ),
      title: Text(
        title,
        style: titleColor == null ? null : TextStyle(color: titleColor),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: variant.subtitleMaxLines,
              overflow: variant.subtitleMaxLines == null
                  ? null
                  : TextOverflow.ellipsis,
            ),
      selected: isSelected,
      enabled: isEnabled,
      textColor: titleColor == null
          ? null
          : WidgetStateColor.resolveWith((states) => colors.inkSecondary),
      trailing: isSelected
          ? Icon(
              Icons.check,
              size: variant.checkIconSize,
              color: colors.primaryText,
            )
          : trailing,
      onTap: onTap,
    );
    if (variant == ListEntryVariant.menu) {
      tile = ListTileTheme(data: buildMenuListTileTheme(colors), child: tile);
    }
    return Semantics(
      container: true,
      expanded: isExpanded,
      value: semanticsValue,
      child: tile,
    );
  }
}
