import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/count_badge.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/lists/section_label.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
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
    this.onShareList,
    this.onOpenMembers,
    this.onDeleteList,
    this.debugSection,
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
  final VoidCallback? onShareList;
  final VoidCallback? onOpenMembers;
  final VoidCallback? onDeleteList;
  final Widget? debugSection;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final menuTranslations = translations.shoppingList.menu;
    final onShareList = this.onShareList;
    final onOpenMembers = this.onOpenMembers;
    final onDeleteList = this.onDeleteList;
    return BottomSheetFrame(
      title: shoppingListDisplayName(translations, listName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(text: menuTranslations.sectionList),
          if (onShareList != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Symbols.person_add_rounded,
              title: menuTranslations.share,
              onTap: onShareList,
            ),
          if (onOpenMembers != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Symbols.group_rounded,
              title: menuTranslations.members,
              onTap: onOpenMembers,
            ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.swap_vert_rounded,
            title: menuTranslations.sortCategories,
            onTap: onSortCategories,
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.edit_rounded,
            title: menuTranslations.rename,
            onTap: onRename,
          ),
          SectionLabel(text: menuTranslations.sectionRemove, hasDivider: true),
          _CleanupEntry(
            icon: Symbols.checklist_rtl_rounded,
            title: menuTranslations.deleteChecked,
            count: checkedItemCount,
            onTap: onRemoveChecked,
          ),
          _CleanupEntry(
            icon: Symbols.delete_sweep_rounded,
            title: menuTranslations.deleteAll,
            count: totalItemCount,
            isDestructive: true,
            onTap: onClearList,
          ),
          if (onDeleteList != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Symbols.delete_rounded,
              title: menuTranslations.deleteList,
              isDestructive: true,
              onTap: onDeleteList,
            ),
          SectionLabel(text: menuTranslations.sectionApp, hasDivider: true),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.settings_rounded,
            title: translations.settings.title,
            onTap: onOpenSettings,
          ),
          ?debugSection,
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
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final hasItems = count > 0;
    return ListEntry(
      variant: ListEntryVariant.menu,
      icon: icon,
      title: title,
      isDestructive: isDestructive,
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
