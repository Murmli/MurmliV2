import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/selectable_chip.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/measurement_unit.dart';
import '../items/measurement_unit_text.dart';

const _fixedUnits = [
  MeasurementUnit.piece,
  MeasurementUnit.gram,
  MeasurementUnit.kilogram,
];

const _labelSpacing = 6.0;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _labelSpacing,
      children: [
        Text(
          translations.shoppingList.editor.unit,
          style: TextTheme.of(context).labelLarge!.copyWith(
            fontWeight: FontWeight.w700,
            color: context.colors.inkSecondary,
          ),
        ),
        Wrap(
          spacing: AppSpacing.space8,
          runSpacing: AppSpacing.space8,
          children: [
            for (final unit in [..._fixedUnits, ?extraUnit])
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
                trailingIcon: Icons.expand_more,
                onTap: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
