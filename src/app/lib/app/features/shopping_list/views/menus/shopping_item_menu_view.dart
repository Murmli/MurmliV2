import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/components/text_badge.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_last_change.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';
import '../items/last_change_label.dart';
import '../items/quantity_label.dart';

class ShoppingItemMenuView extends StatelessWidget {
  const ShoppingItemMenuView({
    required this.item,
    required this.onEdit,
    required this.onChangeCategory,
    required this.onDelete,
    this.lastChange,
    super.key,
  });

  final ShoppingItem item;
  final VoidCallback onEdit;
  final VoidCallback onChangeCategory;
  final VoidCallback onDelete;
  final ShoppingItemLastChange? lastChange;

  @override
  Widget build(BuildContext context) {
    final itemTranslations = context.t.shoppingList.item;
    final recipeLink = item.recipeLink;
    final lastChange = this.lastChange;
    final comingSoonBadge = ExcludeSemantics(
      child: TextBadge(label: itemTranslations.comingSoon),
    );
    return BottomSheetFrame(
      header: _Header(item: item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lastChange != null)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                vertical: AppSpacing.space8,
              ),
              child: Text(
                lastChangeLabel(context.t, lastChange),
                style: AppTypography.smallLabel.copyWith(
                  color: context.colors.inkSecondary,
                ),
              ),
            ),
          const Divider(),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.edit_rounded,
            title: itemTranslations.edit,
            onTap: onEdit,
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.category_rounded,
            title: itemTranslations.changeCategory,
            onTap: onChangeCategory,
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.swap_horiz_rounded,
            title: itemTranslations.alternative,
            isEnabled: false,
            trailing: comingSoonBadge,
            semanticsValue: itemTranslations.comingSoonHint,
          ),
          if (recipeLink != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Symbols.menu_book_rounded,
              title: itemTranslations.showRecipe,
              subtitle: recipeLink.recipeName,
              isEnabled: false,
              trailing: comingSoonBadge,
              semanticsValue: itemTranslations.comingSoonHint,
            ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.delete_rounded,
            title: itemTranslations.delete,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.item});

  static const double _lineGap = 2;

  final ShoppingItem item;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final quantity = quantityLabel(translations, item);
    return Row(
      spacing: AppSpacing.space12,
      children: [
        CategoryTile(
          family: item.category.tileFamily,
          iconAsset: item.category.iconAsset,
          size: CategoryTileSize.menuHeader,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _lineGap,
            children: [
              Semantics(
                header: true,
                child: Text(
                  quantity == null ? item.name : '${item.name} · $quantity',
                  style: AppTypography.dialogTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                marketCategoryLabel(translations, item.category),
                style: AppTypography.smallLabel.copyWith(
                  color: colors.inkSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
