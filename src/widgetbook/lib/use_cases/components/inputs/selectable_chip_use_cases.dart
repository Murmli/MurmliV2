import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'States',
  type: SelectableChip,
  path: '[Components]/Inputs',
)
Widget statesSelectableChip(BuildContext context) {
  final shoppingList = context.t.shoppingList;
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space16,
      runSpacing: AppSpacing.space16,
      children: [
        StateCell(
          label: 'Unselected',
          child: SelectableChip(
            label: shoppingList.units.kilogram.abbreviation,
            isSelected: false,
            onTap: () {},
          ),
        ),
        StateCell(
          label: 'Selected',
          child: SelectableChip(
            label: shoppingList.units.kilogram.abbreviation,
            isSelected: true,
            onTap: () {},
          ),
        ),
        StateCell(
          label: 'With icon',
          child: SelectableChip(
            label: shoppingList.editor.moreUnits,
            isSelected: false,
            trailingIcon: Symbols.expand_more_rounded,
            onTap: () {},
          ),
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(
  name: 'Group',
  type: SelectableChip,
  path: '[Components]/Inputs',
)
Widget groupSelectableChip(BuildContext context) => const _ChipGroupDemo();

class _ChipGroupDemo extends StatefulWidget {
  const _ChipGroupDemo();

  @override
  State<_ChipGroupDemo> createState() => _ChipGroupDemoState();
}

class _ChipGroupDemoState extends State<_ChipGroupDemo> {
  int? _selectedIndex = 1;

  @override
  Widget build(BuildContext context) {
    final shoppingList = context.t.shoppingList;
    final labels = [
      shoppingList.units.piece.abbreviation,
      shoppingList.units.gram.abbreviation,
      shoppingList.units.kilogram.abbreviation,
    ];
    return Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: Wrap(
        spacing: AppSpacing.space8,
        runSpacing: AppSpacing.space8,
        children: [
          for (final (index, label) in labels.indexed)
            SelectableChip(
              label: label,
              isSelected: _selectedIndex == index,
              onTap: () => setState(
                () => _selectedIndex = _selectedIndex == index ? null : index,
              ),
            ),
          SelectableChip(
            label: shoppingList.editor.moreUnits,
            isSelected: _selectedIndex == labels.length,
            trailingIcon: Symbols.expand_more_rounded,
            onTap: () => setState(
              () => _selectedIndex = _selectedIndex == labels.length
                  ? null
                  : labels.length,
            ),
          ),
        ],
      ),
    );
  }
}
