import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/themes/lists/menu_list_tile_theme.dart';

/// A menu row that marks its selection with a tinted background instead of a
/// check. Needs a [Material] ancestor, like the [ListTile] it draws.
class SelectableListRow extends StatelessWidget {
  const SelectableListRow({
    required this.title,
    required this.isSelected,
    required this.onTap,
    this.leading,
    this.subtitle,
    this.trailing,
    this.semanticsValue,
    super.key,
  });

  final String title;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? leading;
  final String? subtitle;
  final Widget? trailing;
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subtitle = this.subtitle;
    return Semantics(
      container: true,
      value: semanticsValue,
      child: ListTileTheme(
        data: buildMenuListTileTheme(colors, ListTileTheme.of(context)),
        child: ListTile(
          contentPadding: EdgeInsetsDirectional.only(
            start: AppSpacing.space12,
            end: trailing == null ? AppSpacing.space12 : 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          selected: isSelected,
          selectedTileColor: colors.primarySoft,
          leading: leading,
          title: Text(
            title,
            style: isSelected ? TextStyle(color: colors.primaryText) : null,
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle,
                  style: TextStyle(color: colors.inkSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          trailing: trailing,
          onTap: onTap,
        ),
      ),
    );
  }
}
