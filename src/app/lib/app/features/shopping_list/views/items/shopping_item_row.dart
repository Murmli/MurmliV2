import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/swipe_actions.dart';
import '../../../../ui_kit/components/tiles/check_circle.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import 'quantity_label.dart';
import 'shopping_recipe_line.dart';

const double _stackedQuantityTextScale = 1.5;

class ShoppingItemRow extends StatelessWidget {
  const ShoppingItemRow({
    required this.item,
    required this.showDivider,
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  static const double _targetWidth = kMinInteractiveDimension;

  final ShoppingItem item;
  final bool showDivider;
  final VoidCallback onToggleChecked;
  final VoidCallback onOpenMenu;
  final VoidCallback onEdit;
  final Future<bool> Function() onDelete;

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
        if (showDivider) const Divider(indent: _targetWidth),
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
              Padding(
                padding: const EdgeInsetsDirectional.only(start: _targetWidth),
                child: MergeSemantics(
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
                        onTap: Feedback.wrapForTap(onOpenMenu, context),
                        onLongPress: edit,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: kMinInteractiveDimension,
                          ),
                          child: _RowContent(
                            item: item,
                            onQuantityTap: toggleChecked,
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
  const _RowContent({required this.item, required this.onQuantityTap});

  final ShoppingItem item;
  final VoidCallback onQuantityTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final recipeLink = item.recipeLink;
    final quantity = quantityLabel(context.t, item);
    final stacksQuantity =
        MediaQuery.textScalerOf(context).scale(1) >= _stackedQuantityTextScale;
    final quantityTarget = _QuantityTarget(
      quantity: quantity,
      isChecked: item.checked,
      alignment: stacksQuantity
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      onTap: onQuantityTap,
    );
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 1,
      children: [
        Text(
          item.name,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 20 / 15,
            color: item.checked ? colors.inkTertiary : colors.ink,
            decoration: item.checked ? TextDecoration.lineThrough : null,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (!item.checked && recipeLink != null)
          ShoppingRecipeLine(recipeName: recipeLink.recipeName),
        if (stacksQuantity && quantity != null) quantityTarget,
      ],
    );
    return Row(
      spacing: AppSpacing.space8,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              vertical: AppSpacing.space8,
            ),
            child: details,
          ),
        ),
        if (!stacksQuantity) quantityTarget,
      ],
    );
  }
}

class _QuantityTarget extends StatelessWidget {
  const _QuantityTarget({
    required this.quantity,
    required this.isChecked,
    required this.alignment,
    required this.onTap,
  });

  final String? quantity;
  final bool isChecked;
  final AlignmentDirectional alignment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quantity = this.quantity;
    final colors = context.colors;
    // Not a button of its own for screen readers: the quantity stays in the
    // row's label and the check target names the same action.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: kMinInteractiveDimension,
          minHeight: kMinInteractiveDimension,
        ),
        child: Align(
          alignment: alignment,
          widthFactor: 1,
          heightFactor: 1,
          child: quantity == null
              ? null
              : Text(
                  quantity,
                  style: TextTheme.of(context).labelLarge?.copyWith(
                    color: isChecked ? colors.inkTertiary : colors.inkSecondary,
                  ),
                ),
        ),
      ),
    );
  }
}
