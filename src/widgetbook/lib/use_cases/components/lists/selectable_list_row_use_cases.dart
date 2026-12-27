import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/ui_kit/components/lists/selectable_list_row.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

@widgetbook.UseCase(
  name: 'Default',
  type: SelectableListRow,
  path: '[Components]/Lists',
)
Widget defaultSelectableListRow(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Material(
      type: MaterialType.transparency,
      child: SelectableListRow(
        title: context.knobs.string(
          label: 'Title',
          initialValue: sampleListName,
        ),
        subtitle: context.knobs.stringOrNull(
          label: 'Subtitle',
          initialValue: context.t.shoppingList.openItemCount(n: 3),
        ),
        isSelected: context.knobs.boolean(
          label: 'Selected',
          initialValue: true,
        ),
        onTap: () {},
      ),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'States',
  type: SelectableListRow,
  path: '[Components]/Lists',
)
Widget statesSelectableListRow(BuildContext context) {
  final translations = context.t;
  Widget cell(String label, Widget row) => StateCell(
    label: label,
    width: _cellWidth,
    child: Material(type: MaterialType.transparency, child: row),
  );
  Widget switcherRow({
    required bool isSelected,
    bool isShared = false,
  }) => SelectableListRow(
    title: sampleListName,
    titleIcon: isShared ? Symbols.group_rounded : null,
    titleIconLabel: isShared ? translations.shoppingList.lists.shared : null,
    subtitle: translations.shoppingList.openItemCount(n: 3),
    isSelected: isSelected,
    semanticsValue: isSelected ? translations.shoppingList.lists.opened : null,
    trailing: RoundIconButton(
      variant: RoundIconButtonVariant.plain,
      icon: Symbols.edit_rounded,
      tooltip: translations.shoppingList.lists.renameList(name: sampleListName),
      onPressed: () {},
    ),
    onTap: () {},
  );
  Widget categoryRow({required bool isSelected}) => SelectableListRow(
    leading: CategoryTile(
      family: MarketCategory.dairy.tileFamily,
      iconAsset: MarketCategory.dairy.iconAsset,
      size: CategoryTileSize.alternative,
    ),
    title: marketCategoryLabel(translations, MarketCategory.dairy),
    isSelected: isSelected,
    onTap: () {},
  );
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'SelectableListRow',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            cell('Subtitle and trailing', switcherRow(isSelected: false)),
            cell(
              'Subtitle and trailing, selected',
              switcherRow(isSelected: true),
            ),
            cell('Title icon', switcherRow(isSelected: false, isShared: true)),
            cell('Leading', categoryRow(isSelected: false)),
            cell('Leading, selected', categoryRow(isSelected: true)),
          ],
        ),
      ),
    ],
  );
}
