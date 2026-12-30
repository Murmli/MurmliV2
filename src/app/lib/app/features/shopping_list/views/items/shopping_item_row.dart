import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/swipe_actions.dart';
import '../../../../ui_kit/components/tiles/check_circle.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/items/shopping_item.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import 'quantity_label.dart';
import 'shopping_item_amount.dart';
import 'shopping_item_markers.dart';
import 'shopping_recipe_line.dart';

class ShoppingItemRow extends StatelessWidget {
  const ShoppingItemRow({
    required this.item,
    required this.showDivider,
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    this.lastChangedBy,
    this.isWaitingToSync = false,
    super.key,
  });

  static const double _targetWidth = kMinInteractiveDimension;

  final ShoppingItem item;
  final bool showDivider;
  final VoidCallback onToggleChecked;
  final VoidCallback onOpenMenu;
  final VoidCallback onEdit;
  final Future<bool> Function() onDelete;

  /// The other person whose circle the row shows.
  final ShoppingListMember? lastChangedBy;
  final bool isWaitingToSync;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final name = item.name;

    void toggleChecked() {
      unawaited(AppHaptics.selection());
      onToggleChecked();
    }

    void edit() {
      unawaited(AppHaptics.threshold());
      onEdit();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDivider)
          const Divider(
            indent: _targetWidth,
            endIndent: ShoppingItemAmount.rowEndInset,
          ),
        SwipeActions(
          onDelete: onDelete,
          onCheck: toggleChecked,
          checkLabel: item.checked
              ? translations.shoppingList.item.uncheck
              : translations.shoppingList.item.check,
          // The stack gives the check target the full row height without
          // measuring intrinsic heights.
          child: Stack(
            children: [
              MergeSemantics(
                child: Semantics(
                  button: true,
                  onTapHint: translations.shoppingList.item.openMenu,
                  onLongPressHint: translations.shoppingList.item.openDetails,
                  customSemanticsActions: {
                    CustomSemanticsAction(
                      label: translations.shoppingList.item.delete,
                    ): () =>
                        unawaited(onDelete()),
                  },
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      enableFeedback: false,
                      canRequestFocus: false,
                      onTap: Feedback.wrapForTap(onOpenMenu, context),
                      onLongPress: edit,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: kMinInteractiveDimension,
                        ),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: _targetWidth,
                          ),
                          // On the ink well itself the focus area would
                          // overlap the check circle: Tab would reach the row
                          // first and the arrow keys never the circle.
                          child: Focus(
                            child: _RowContent(
                              item: item,
                              lastChangedBy: lastChangedBy,
                              isWaitingToSync: isWaitingToSync,
                              onAmountTap: toggleChecked,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: _targetWidth,
                child: Semantics(
                  container: true,
                  button: true,
                  excludeSemantics: true,
                  label: item.checked
                      ? translations.shoppingList.uncheckItem(name: name)
                      : translations.shoppingList.checkItem(name: name),
                  onTap: toggleChecked,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: toggleChecked,
                      child: Center(
                        child: CheckCircle(isChecked: item.checked),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RowContent extends StatelessWidget {
  const _RowContent({
    required this.item,
    required this.lastChangedBy,
    required this.isWaitingToSync,
    required this.onAmountTap,
  });

  final ShoppingItem item;
  final ShoppingListMember? lastChangedBy;
  final bool isWaitingToSync;
  final VoidCallback onAmountTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final recipeLink = item.recipeLink;
    final quantity = quantityLabel(context.t, item);
    final stacksQuantity =
        MediaQuery.textScalerOf(context).scale(1) >=
        AppTypography.stackedRowTextScale;
    final amount = ShoppingItemAmount(
      quantity: quantity,
      isChecked: item.checked,
      isStacked: stacksQuantity,
      lastChangedBy: lastChangedBy,
      markers: shoppingItemMarkers(item, isWaitingToSync: isWaitingToSync),
      onTap: onAmountTap,
    );
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.name,
          style: AppTypography.rowTitle.copyWith(
            color: item.checked ? colors.inkTertiary : colors.ink,
            decoration: item.checked ? TextDecoration.lineThrough : null,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (!item.checked && recipeLink != null)
          ShoppingRecipeLine(recipeName: recipeLink.recipeName),
        if (stacksQuantity) amount,
      ],
    );
    return Row(
      spacing: AppSpacing.space8,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              top: AppSpacing.space8,
              bottom: AppSpacing.space8,
              end: stacksQuantity ? ShoppingItemAmount.rowEndInset : 0,
            ),
            child: details,
          ),
        ),
        if (!stacksQuantity) amount,
      ],
    );
  }
}
