import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/categories/market_category.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';

const _minimumRowHeight = 56.0;
const _handleWidth = 32.0;

class ShoppingCategoryOrderRow extends StatelessWidget {
  const ShoppingCategoryOrderRow({
    required this.category,
    required this.index,
    required this.count,
    required this.onMoveUp,
    required this.onMoveDown,
    this.moveUpFocusNode,
    this.moveDownFocusNode,
    super.key,
  });

  final MarketCategory category;
  final int index;
  final int count;

  /// Without it the up button is disabled.
  final VoidCallback? onMoveUp;

  /// Without it the down button is disabled.
  final VoidCallback? onMoveDown;
  final FocusNode? moveUpFocusNode;
  final FocusNode? moveDownFocusNode;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final orderTranslations = translations.shoppingList.categoryOrder;
    final name = marketCategoryLabel(translations, category);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _minimumRowHeight),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: SizedBox(
              width: _handleWidth,
              height: _minimumRowHeight,
              child: ExcludeSemantics(
                child: Icon(
                  Symbols.drag_indicator_rounded,
                  size: AppIconSize.medium,
                  color: context.colors.inkTertiary,
                ),
              ),
            ),
          ),
          Expanded(
            child: ReorderableDelayedDragStartListener(
              index: index,
              child: Semantics(
                label: orderTranslations.position(
                  name: name,
                  index: index + 1,
                  count: count,
                ),
                excludeSemantics: true,
                child: Row(
                  spacing: AppSpacing.space12,
                  children: [
                    CategoryTile(
                      family: category.tileFamily,
                      iconAsset: category.iconAsset,
                    ),
                    Expanded(
                      child: Text(
                        name,
                        style: TextTheme.of(context).bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          RoundIconButton(
            variant: RoundIconButtonVariant.plainSmallIcon,
            icon: Symbols.keyboard_arrow_up_rounded,
            tooltip: orderTranslations.moveUp(name: name),
            onPressed: onMoveUp,
            focusNode: moveUpFocusNode,
          ),
          RoundIconButton(
            variant: RoundIconButtonVariant.plainSmallIcon,
            icon: Symbols.keyboard_arrow_down_rounded,
            tooltip: orderTranslations.moveDown(name: name),
            onPressed: onMoveDown,
            focusNode: moveDownFocusNode,
          ),
        ],
      ),
    );
  }
}
