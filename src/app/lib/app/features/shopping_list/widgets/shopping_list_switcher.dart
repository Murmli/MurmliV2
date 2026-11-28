import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../home/home_tab.dart';
import '../models/shopping_list_summary.dart';
import '../providers/opened_shopping_list_provider.dart';
import '../providers/shopping_list_repository.dart';
import '../shopping_list_actions.dart';
import '../shopping_list_name.dart';
import 'shopping_list_sheet_entry.dart';

const _collapsedHeightFactor = 0.6;

/// Shows all lists and opens the one the user taps. [listUnavailable] adds
/// the hint that the opened list has disappeared.
Future<void> showShoppingListSwitcher(
  BuildContext context,
  WidgetRef ref, {
  bool listUnavailable = false,
}) async {
  final wantsNewList = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _ShoppingListSwitcher(listUnavailable: listUnavailable),
  );
  if (wantsNewList == true && context.mounted) {
    await createAndOpenShoppingList(context, ref);
  }
}

class _ShoppingListSwitcher extends HookConsumerWidget {
  const _ShoppingListSwitcher({required this.listUnavailable});

  final bool listUnavailable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t;
    final listsTranslations = translations.shoppingList.lists;
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final isExpanded = useState(false);
    final lists = ref.watch(shoppingListsProvider).value ?? const [];
    final openedListId = ref.watch(currentShoppingListIdProvider);
    final canCreateList =
        lists.where((list) => list.isOwned).length < maxOwnedShoppingLists;

    Future<void> open(ShoppingListSummary list) async {
      await ref.read(lastOpenedShoppingListIdProvider.notifier).open(list.id);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }

    final listView = ListView.separated(
      shrinkWrap: !isExpanded.value,
      itemCount: lists.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (_, index) {
        final list = lists[index];
        final isOpened = list.id == openedListId;
        final displayName = shoppingListDisplayName(list.name, translations);
        return Row(
          children: [
            Expanded(
              child: ShoppingListSheetEntry(
                icon: HomeTab.shoppingList.icon,
                label: displayName,
                subtitle: translations.shoppingList.openItemCount(
                  n: list.openItemCount,
                ),
                isSelected: isOpened,
                trailing: isOpened
                    ? Icon(Icons.check, size: 22, color: colors.primaryText)
                    : null,
                onTap: () => unawaited(open(list)),
              ),
            ),
            IconButton(
              tooltip: listsTranslations.renameList(name: displayName),
              icon: Icon(Icons.edit_outlined, color: colors.inkSecondary),
              onPressed: () => unawaited(
                renameShoppingList(
                  context,
                  ref,
                  listId: list.id,
                  currentName: list.name,
                ),
              ),
            ),
          ],
        );
      },
    );
    final content = Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.screenMargin,
        end: AppSpacing.screenMargin,
        bottom: 34,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.space8,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    listsTranslations.title,
                    style: textTheme.headlineSmall!.copyWith(
                      fontSize: 22,
                      height: 28 / 22,
                      fontVariations: const [FontVariation.opticalSize(22)],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: isExpanded.value
                    ? listsTranslations.collapse
                    : listsTranslations.expand,
                icon: Icon(
                  isExpanded.value
                      ? Icons.close_fullscreen
                      : Icons.open_in_full,
                  color: colors.inkSecondary,
                ),
                onPressed: () => isExpanded.value = !isExpanded.value,
              ),
            ],
          ),
          if (listUnavailable) const _UnavailableHint(),
          if (isExpanded.value)
            Expanded(child: listView)
          else
            Flexible(child: listView),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AppSpacing.space4),
            child: FilledButton.tonalIcon(
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
                textStyle: WidgetStatePropertyAll(
                  textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              onPressed: canCreateList
                  ? () => Navigator.of(context).pop(true)
                  : null,
              icon: const Icon(Icons.add),
              label: Text(listsTranslations.newList),
            ),
          ),
        ],
      ),
    );
    return isExpanded.value
        ? SizedBox(height: double.infinity, child: content)
        : ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.sizeOf(context).height * _collapsedHeightFactor,
            ),
            child: content,
          );
  }
}

class _UnavailableHint extends StatelessWidget {
  const _UnavailableHint();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 14,
          vertical: AppSpacing.space12,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceSecondary,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          context.t.shoppingList.lists.unavailable,
          style: TextTheme.of(context).bodySmall!.copyWith(
            fontWeight: FontWeight.w600,
            color: colors.inkSecondary,
          ),
        ),
      ),
    );
  }
}
