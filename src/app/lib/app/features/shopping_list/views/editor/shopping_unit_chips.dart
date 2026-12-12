import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/field_label.dart';
import '../../../../ui_kit/components/inputs/scrolling_chip_row.dart';
import '../../../../ui_kit/components/inputs/selectable_chip.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/items/measurement_unit.dart';
import '../items/measurement_unit_text.dart';

const _fixedUnits = [
  MeasurementUnit.piece,
  MeasurementUnit.gram,
  MeasurementUnit.kilogram,
];

class ShoppingUnitChips extends StatelessWidget {
  const ShoppingUnitChips({
    required this.selectedUnit,
    required this.onChanged,
    super.key,
  });

  final MeasurementUnit? selectedUnit;
  final ValueChanged<MeasurementUnit?> onChanged;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final selected = selectedUnit;
    final extraUnit = selected != null && !_fixedUnits.contains(selected)
        ? selected
        : null;
    final menuUnits = [
      for (final unit in MeasurementUnit.values)
        if (!_fixedUnits.contains(unit)) unit,
    ];
    final chipUnits = [..._fixedUnits, ?extraUnit];
    return FieldLabel(
      label: translations.shoppingList.editor.unit,
      child: ScrollingChipRow(
        initiallyVisibleIndex: selected == null
            ? null
            : chipUnits.indexOf(selected),
        children: [
          for (final unit in chipUnits)
            SelectableChip(
              label: measurementUnitAbbreviation(translations, unit),
              semanticsLabel: measurementUnitName(translations, unit),
              isSelected: unit == selected,
              onTap: () => onChanged(unit == selected ? null : unit),
            ),
          MenuAnchor(
            menuChildren: [
              for (final unit in menuUnits)
                MenuItemButton(
                  onPressed: () => onChanged(unit),
                  child: Text(measurementUnitName(translations, unit)),
                ),
            ],
            builder: (context, controller, _) => SelectableChip(
              label: translations.shoppingList.editor.moreUnits,
              isSelected: false,
              trailingIcon: Symbols.expand_more_rounded,
              onTap: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
          ),
        ],
      ),
    );
  }
}
