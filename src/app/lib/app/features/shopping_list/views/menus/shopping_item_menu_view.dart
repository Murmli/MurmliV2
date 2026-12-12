import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/items/shopping_item.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';
import '../items/quantity_label.dart';

class ShoppingItemMenuView extends StatelessWidget {
  const ShoppingItemMenuView({
    required this.item,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  final ShoppingItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final itemTranslations = context.t.shoppingList.item;
    final recipeLink = item.recipeLink;
    return BottomSheetFrame(
      header: _Header(item: item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.edit_rounded,
            title: itemTranslations.edit,
            onTap: onEdit,
          ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.swap_horiz_rounded,
            title: itemTranslations.alternative,
            isEnabled: false,
            trailing: const _ComingSoonBadge(),
            semanticsValue: itemTranslations.comingSoonHint,
          ),
          if (recipeLink != null)
            ListEntry(
              variant: ListEntryVariant.menu,
              icon: Symbols.menu_book_rounded,
              title: itemTranslations.showRecipe,
              subtitle: recipeLink.recipeName,
              isEnabled: false,
              trailing: const _ComingSoonBadge(),
              semanticsValue: itemTranslations.comingSoonHint,
            ),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.delete_rounded,
            title: itemTranslations.delete,
            isDestructive: true,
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

class _ComingSoonBadge extends StatelessWidget {
  const _ComingSoonBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.surfaceSecondary,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space8,
            vertical: AppSpacing.space4,
          ),
          child: Text(
            context.t.shoppingList.item.comingSoon,
            style: AppTypography.smallLabel.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
