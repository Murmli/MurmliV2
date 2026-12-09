import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/count_badge.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/lists/section_label.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../lists/shopping_list_name.dart';

class ShoppingListMenuView extends StatelessWidget {
  const ShoppingListMenuView({
    required this.listName,
    required this.checkedItemCount,
    required this.totalItemCount,
    required this.onRemoveChecked,
    required this.onClearList,
    required this.onSortCategories,
    required this.onRename,
    required this.onOpenSettings,
    this.onDeleteList,
    this.onAddSampleItems,
    super.key,
  });

  final String listName;
  final int checkedItemCount;
  final int totalItemCount;
  final VoidCallback onRemoveChecked;
  final VoidCallback onClearList;
  final VoidCallback onSortCategories;
  final VoidCallback onRename;
  final VoidCallback onOpenSettings;
  final VoidCallback? onDeleteList;
  final VoidCallback? onAddSampleItems;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final menuTranslations = translations.shoppingList.menu;
    final onDeleteList = this.onDeleteList;
    final onAddSampleItems = this.onAddSampleItems;
    return BottomSheetFrame(
      title: shoppingListDisplayName(translations, listName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(text: menuTranslations.sectionCleanup),
          _CleanupEntry(
            icon: Icons.checklist_rtl,
            title: menuTranslations.deleteChecked,
            count: checkedItemCount,
            onTap: onRemoveChecked,
          ),
          _CleanupEntry(
            icon: Icons.delete_sweep_outlined,
            title: menuTranslations.deleteAll,
            count: totalItemCount,
            onTap: onClearList,
          ),
          SectionLabel(text: menuTranslations.sectionList, hasDivider: true),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Icons.swap_vert,
            title: menuTranslations.sortCategories,
            onTap: onSortCategories,
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Icons.edit_outlined,
            title: menuTranslations.rename,
            onTap: onRename,
          ),
          if (onDeleteList != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Icons.delete_outline,
              title: menuTranslations.deleteList,
              isDestructive: true,
              onTap: onDeleteList,
            ),
          const Padding(
            padding: EdgeInsetsDirectional.only(top: AppSpacing.space4),
            child: Divider(),
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Icons.settings_outlined,
            title: translations.settings.title,
            onTap: onOpenSettings,
          ),
          if (onAddSampleItems != null) ...[
            SectionLabel(
              text: menuTranslations.sectionDevelopment,
              hasDivider: true,
            ),
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Icons.playlist_add,
              title: menuTranslations.addSampleItems,
              onTap: onAddSampleItems,
            ),
          ],
        ],
      ),
    );
  }
}

class _CleanupEntry extends StatelessWidget {
  const _CleanupEntry({
    required this.icon,
    required this.title,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasItems = count > 0;
    return ListEntry(
      variant: ListEntryVariant.menu,
      icon: icon,
      title: title,
      isEnabled: hasItems,
      onTap: hasItems ? onTap : null,
      trailing: hasItems
          ? ExcludeSemantics(child: CountBadge(count: count))
          : null,
      semanticsValue: hasItems
          ? context.t.shoppingList.menu.itemCount(n: count)
          : null,
    );
  }
}
