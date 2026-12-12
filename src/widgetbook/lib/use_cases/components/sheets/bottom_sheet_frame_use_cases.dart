import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_typography.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _rows(BuildContext context) {
  final item = context.t.shoppingList.item;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListEntry(
        variant: ListEntryVariant.menu,
        icon: Symbols.edit_rounded,
        title: item.edit,
        onTap: () {},
      ),
      ListEntry(
        variant: ListEntryVariant.menu,
        icon: Symbols.swap_horiz_rounded,
        title: item.alternative,
        onTap: () {},
      ),
      ListEntry(
        variant: ListEntryVariant.menu,
        icon: Symbols.delete_rounded,
        title: item.delete,
        isDestructive: true,
        onTap: () {},
      ),
    ],
  );
}

@widgetbook.UseCase(
  name: 'Default',
  type: BottomSheetFrame,
  path: '[Components]/Sheets',
)
Widget defaultBottomSheetFrame(BuildContext context) {
  final height = context.knobs.object.dropdown<BottomSheetHeight>(
    label: 'Height',
    options: BottomSheetHeight.values,
    initialOption: BottomSheetHeight.fitContent,
    labelBuilder: (value) => value.name,
  );
  return SheetPreview(
    builder: (sheetContext, close) => BottomSheetFrame(
      title: context.t.shoppingList.item.openMenu,
      height: height,
      child: _rows(sheetContext),
    ),
  );
}

@widgetbook.UseCase(
  name: 'With header',
  type: BottomSheetFrame,
  path: '[Components]/Sheets',
)
Widget withHeaderBottomSheetFrame(BuildContext context) => SheetPreview(
  builder: (sheetContext, close) {
    final colors = sheetContext.colors;
    return BottomSheetFrame(
      header: Row(
        spacing: AppSpacing.space12,
        children: [
          CategoryTile(
            family: MarketCategory.beverages.tileFamily,
            iconAsset: MarketCategory.beverages.iconAsset,
            size: CategoryTileSize.menuHeader,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t.shoppingList.item.openMenu,
                  style: AppTypography.dialogTitle,
                ),
                Text(
                  marketCategoryLabel(context.t, MarketCategory.beverages),
                  style: AppTypography.smallLabel.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      child: _rows(sheetContext),
    );
  },
);

@widgetbook.UseCase(
  name: 'With actions',
  type: BottomSheetFrame,
  path: '[Components]/Sheets',
)
Widget withActionsBottomSheetFrame(BuildContext context) {
  final translations = context.t.shoppingList;
  return SheetPreview(
    builder: (sheetContext, close) => BottomSheetFrame(
      title: translations.item.edit,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space12,
        children: [
          FilledButton(
            onPressed: () => close(null),
            child: Text(translations.lists.noList.create),
          ),
          OutlinedButton(
            onPressed: () => close(null),
            child: Text(translations.checkedSectionClear),
          ),
        ],
      ),
      child: PillInputField(
        hint: translations.entry.hint,
        label: translations.entry.label,
        sendLabel: translations.entry.send,
        onSubmitted: (_) {},
      ),
    ),
  );
}

@widgetbook.UseCase(
  name: 'Long content',
  type: BottomSheetFrame,
  path: '[Components]/Sheets',
)
Widget longContentBottomSheetFrame(BuildContext context) => SheetPreview(
  builder: (sheetContext, close) => BottomSheetFrame(
    title: context.t.shoppingList.item.openMenu,
    height: BottomSheetHeight.capped,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < 30; index++)
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.label_rounded,
            title: marketCategoryLabel(
              context.t,
              MarketCategory.values[index % MarketCategory.values.length],
            ),
            onTap: () {},
          ),
      ],
    ),
  ),
);
