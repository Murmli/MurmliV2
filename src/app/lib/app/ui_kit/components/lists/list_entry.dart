import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../../foundations/themes/lists/menu_list_tile_theme.dart';
import '../icon_tile.dart';
import '../ink_outset.dart';

enum ListEntryVariant {
  standard(tileTone: IconTileTone.brand, checkIconSize: 24),
  menu(
    tileTone: IconTileTone.neutral,
    checkIconSize: 22,
    hasMenuMeasures: true,
    subtitleMaxLines: 1,
  ),

  /// Like [menu] for a subtitle that must stay complete with large text.
  menuWithFullSubtitle(
    tileTone: IconTileTone.neutral,
    checkIconSize: 22,
    hasMenuMeasures: true,
  );

  const ListEntryVariant({
    required this.tileTone,
    required this.checkIconSize,
    this.hasMenuMeasures = false,
    this.subtitleMaxLines,
  });

  final IconTileTone tileTone;
  final double checkIconSize;
  final bool hasMenuMeasures;
  final int? subtitleMaxLines;
}

/// Needs a [Material] ancestor, like the [ListTile] it draws.
class ListEntry extends StatelessWidget {
  const ListEntry({
    required this.title,
    this.icon,
    this.leading,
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
  }) : assert(
         (icon == null) != (leading == null),
         'Pass exactly one of icon and leading.',
       );

  final IconData? icon;

  /// Replaces the icon tile. The entry draws it as is, in every state.
  final Widget? leading;
  final String title;
  final ListEntryVariant variant;
  final String? subtitle;
  final Widget? trailing;

  /// An entry without [onTap] is static: it keeps its normal colors and is no
  /// button in the semantics.
  final VoidCallback? onTap;
  final bool isEnabled;

  /// Shows a check at the end of the entry, before [trailing] when both are
  /// set.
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
    final icon = this.icon;
    final trailing = this.trailing;
    final check = Icon(
      Symbols.check_rounded,
      size: variant.checkIconSize,
      color: colors.primaryText,
    );
    final end = !isSelected
        ? trailing
        : trailing == null
        ? check
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.space4,
            children: [check, trailing],
          );
    Widget tile = ListTile(
      contentPadding: variant.hasMenuMeasures ? InkOutset.contentPadding : null,
      leading:
          leading ??
          IconTile(
            icon: icon!,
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
      // Without the pin a disabled tile paints subtitle and trailing text in
      // ThemeData.disabledColor, which is no token.
      textColor: titleColor == null
          ? null
          : WidgetStateColor.resolveWith((states) => colors.inkSecondary),
      // CardGroup aligns the tile at the top, where a shorter end would sit above
      // the center of the icon tile.
      trailing: end == null
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: IconTileSize.small.edge),
              child: Center(widthFactor: 1, heightFactor: 1, child: end),
            ),
      onTap: onTap,
    );
    if (variant.hasMenuMeasures) {
      tile = ListTileTheme(
        data: buildMenuListTileTheme(colors, ListTileTheme.of(context)),
        child: InkOutset(child: tile),
      );
    }
    return Semantics(
      container: true,
      expanded: isExpanded,
      value: semanticsValue,
      child: tile,
    );
  }
}
