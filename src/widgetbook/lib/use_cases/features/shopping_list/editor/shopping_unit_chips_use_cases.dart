import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_unit_chips.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingUnitChips,
  path: '[Features]/Shopping list/Editor',
)
Widget defaultShoppingUnitChips(BuildContext context) => _unitChips(
  key: const ValueKey('defaultShoppingUnitChips'),
  initialUnit: MeasurementUnit.gram,
);

@widgetbook.UseCase(
  name: 'Extra unit',
  type: ShoppingUnitChips,
  path: '[Features]/Shopping list/Editor',
)
Widget extraUnitShoppingUnitChips(BuildContext context) => _unitChips(
  key: const ValueKey('extraUnitShoppingUnitChips'),
  initialUnit: MeasurementUnit.milliliter,
);

Widget _unitChips({required Key key, required MeasurementUnit initialUnit}) =>
    ValueDemo<MeasurementUnit?>(
      key: key,
      initialValue: initialUnit,
      builder: (context, selectedUnit, onChanged) => Material(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
          child: ShoppingUnitChips(
            selectedUnit: selectedUnit,
            onChanged: onChanged,
          ),
        ),
      ),
    );
