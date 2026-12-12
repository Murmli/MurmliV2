import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/swipe_to_delete.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import '../categories/market_category_appearance.dart';
import 'quantity_label.dart';

const double _contentInset = 6;
const double _contentSpacing = 10;
const double _recipeLineSpacing = 6;
const double _recipeDotSize = 6;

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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDivider) const Divider(),
        SwipeToDelete(
          onDelete: onDelete,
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
                        onTap: onOpenMenu,
                        onLongPress: onEdit,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: kMinInteractiveDimension,
                          ),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: _contentInset,
                            ),
                            child: _RowContent(item: item),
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
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: AppSpacing.space4,
                          ),
                          child: CategoryTile(
                            iconAsset: item.category.iconAsset,
                            family: item.category.tileFamily,
                            isChecked: item.checked,
                          ),
                        ),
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
  const _RowContent({required this.item});

  final ShoppingItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final recipeLink = item.recipeLink;
    final quantity = quantityLabel(context.t, item);
    return Row(
      spacing: _contentSpacing,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              vertical: AppSpacing.space8,
            ),
            child: Column(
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
                    decoration: item.checked
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!item.checked && recipeLink != null)
                  _RecipeLine(recipeName: recipeLink.recipeName),
              ],
            ),
          ),
        ),
        if (quantity != null)
          Text(
            quantity,
            style: textTheme.labelLarge?.copyWith(
              color: item.checked ? colors.inkTertiary : colors.inkSecondary,
            ),
          ),
      ],
    );
  }
}

class _RecipeLine extends StatelessWidget {
  const _RecipeLine({required this.recipeName});

  final String recipeName;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: _recipeLineSpacing,
      children: [
        ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
            ),
            child: const SizedBox.square(dimension: _recipeDotSize),
          ),
        ),
        Flexible(
          child: Text(
            recipeName,
            style: TextTheme.of(context).labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 14 / 11,
              color: colors.primaryText,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
