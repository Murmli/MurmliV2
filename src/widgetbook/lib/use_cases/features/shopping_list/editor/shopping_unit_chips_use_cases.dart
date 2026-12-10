import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_unit_chips.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingUnitChips,
  path: '[Features]/Shopping list/Editor',
)
Widget defaultShoppingUnitChips(BuildContext context) =>
    const _UnitChipsDemo(initialUnit: MeasurementUnit.gram);

@widgetbook.UseCase(
  name: 'Extra unit',
  type: ShoppingUnitChips,
  path: '[Features]/Shopping list/Editor',
)
Widget extraUnitShoppingUnitChips(BuildContext context) =>
    const _UnitChipsDemo(initialUnit: MeasurementUnit.milliliter);

class _UnitChipsDemo extends StatefulWidget {
  const _UnitChipsDemo({required this.initialUnit});

  final MeasurementUnit initialUnit;

  @override
  State<_UnitChipsDemo> createState() => _UnitChipsDemoState();
}

class _UnitChipsDemoState extends State<_UnitChipsDemo> {
  late MeasurementUnit? _selectedUnit = widget.initialUnit;

  @override
  Widget build(BuildContext context) => Material(
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: ShoppingUnitChips(
        selectedUnit: _selectedUnit,
        onChanged: (unit) => setState(() => _selectedUnit = unit),
      ),
    ),
  );
}
