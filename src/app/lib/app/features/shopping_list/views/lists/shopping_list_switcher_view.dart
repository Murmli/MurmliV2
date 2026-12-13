import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../ui_kit/foundations/themes/lists/menu_list_tile_theme.dart';
import '../../models/lists/shopping_list_choices.dart';
import '../../models/lists/shopping_list_summary.dart';
import '../../models/lists/vanished_shopping_list.dart';
import 'open_item_count_label.dart';
import 'shopping_list_name.dart';

class ShoppingListSwitcherView extends HookWidget {
  const ShoppingListSwitcherView({
    required this.choices,
    required this.onOpenList,
    required this.onRenameList,
    required this.onCreateList,
    this.vanished,
    this.onClosed,
    super.key,
  });

  final ShoppingListChoices choices;
  final VanishedShoppingList? vanished;
  final ValueChanged<String> onOpenList;
  final ValueChanged<String> onRenameList;
  final VoidCallback onCreateList;

  /// Runs once after the view has left the tree, and only when a vanished list
  /// was shown. The host acknowledges the notice here.
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final listTranslations = translations.shoppingList.lists;
    final vanished = this.vanished;
    final isExpanded = useState(false);
    final latest = useRef((vanished: vanished, onClosed: onClosed));
    latest.value = (vanished: vanished, onClosed: onClosed);
    useEffect(
      () => () {
        // Dispose runs with a locked tree, so the host may only set state after the frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final current = latest.value;
          if (current.vanished != null) {
            current.onClosed?.call();
          }
        });
      },
      const [],
    );
    return BottomSheetFrame(
      title: listTranslations.title,
      height: isExpanded.value
          ? BottomSheetHeight.expanded
          : BottomSheetHeight.capped,
      trailing: RoundIconButton(
        variant: RoundIconButtonVariant.plain,
        icon: isExpanded.value
            ? Symbols.close_fullscreen_rounded
            : Symbols.open_in_full_rounded,
        tooltip: isExpanded.value
            ? listTranslations.collapse
            : listTranslations.expand,
        onPressed: () => isExpanded.value = !isExpanded.value,
      ),
      actions: FilledButton.tonalIcon(
        icon: const Icon(Symbols.add_rounded),
        label: Text(listTranslations.newList),
        onPressed: choices.canCreateList ? onCreateList : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (vanished != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                top: AppSpacing.space8,
                bottom: AppSpacing.space12,
              ),
              child: InlineNotice(
                tone: InlineNoticeTone.info,
                icon: Symbols.info_rounded,
                title: listTranslations.unavailable.title,
                message: listTranslations.unavailable.message(
                  name: shoppingListDisplayName(
                    translations,
                    vanished.listName,
                  ),
                ),
                isLiveRegion: true,
              ),
            ),
          for (final (index, list) in choices.lists.indexed) ...[
            if (index > 0) const Divider(),
            _ListRow(
              list: list,
              isOpened: list.id == choices.openedListId,
              onOpenList: onOpenList,
              onRenameList: onRenameList,
            ),
          ],
        ],
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.list,
    required this.isOpened,
    required this.onOpenList,
    required this.onRenameList,
  });

  final ShoppingListSummary list;
  final bool isOpened;
  final ValueChanged<String> onOpenList;
  final ValueChanged<String> onRenameList;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final displayName = shoppingListDisplayName(translations, list.name);
    return Semantics(
      container: true,
      value: isOpened ? translations.shoppingList.lists.opened : null,
      child: ListTileTheme(
        data: buildMenuListTileTheme(colors, ListTileTheme.of(context)),
        child: ListTile(
          contentPadding: const EdgeInsetsDirectional.only(
            start: AppSpacing.space12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          selected: isOpened,
          selectedTileColor: colors.primarySoft,
          title: Text(
            displayName,
            style: isOpened ? TextStyle(color: colors.primaryText) : null,
          ),
          subtitle: Text(
            openItemCountLabel(translations, list.openItemCount),
            style: TextStyle(color: colors.inkSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: RoundIconButton(
            variant: RoundIconButtonVariant.plain,
            icon: Symbols.edit_rounded,
            tooltip: translations.shoppingList.lists.renameList(
              name: displayName,
            ),
            onPressed: () => onRenameList(list.id),
          ),
          onTap: () => onOpenList(list.id),
        ),
      ),
    );
  }
}
