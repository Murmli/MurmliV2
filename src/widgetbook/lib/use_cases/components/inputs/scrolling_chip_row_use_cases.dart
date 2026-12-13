import 'package:app/app/ui_kit/components/inputs/scrolling_chip_row.dart';
import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _narrowWidth = 180.0;

@widgetbook.UseCase(
  name: 'States',
  type: ScrollingChipRow,
  path: '[Components]/Inputs',
)
Widget statesScrollingChipRow(BuildContext context) {
  final shoppingList = context.t.shoppingList;
  final units = shoppingList.units;
  List<Widget> chips({required int selectedIndex}) => [
    for (final (index, label) in [
      units.piece.abbreviation,
      units.gram.abbreviation,
      units.kilogram.abbreviation,
      units.milliliter.abbreviation,
    ].indexed)
      SelectableChip(
        label: label,
        isSelected: index == selectedIndex,
        onTap: () {},
      ),
    SelectableChip(
      label: shoppingList.editor.moreUnits,
      isSelected: false,
      trailingIcon: Symbols.expand_more_rounded,
      onTap: () {},
    ),
  ];
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.space16,
      children: [
        StateCell(
          label: 'Overflowing',
          width: _narrowWidth,
          child: ScrollingChipRow(children: chips(selectedIndex: 1)),
        ),
        StateCell(
          label: 'Selected chip at the end',
          width: _narrowWidth,
          child: ScrollingChipRow(
            initiallyVisibleIndex: 3,
            children: chips(selectedIndex: 3),
          ),
        ),
        StateCell(
          label: 'Fitting',
          child: ScrollingChipRow(children: chips(selectedIndex: 0)),
        ),
      ],
    ),
  );
}
