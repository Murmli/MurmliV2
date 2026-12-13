import '../../../../../i18n/strings.g.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/quantity_format.dart';
import '../../models/items/shopping_item.dart';
import 'measurement_unit_text.dart';

const _metricFactor = 1000;

String? quantityLabel(Translations translations, ShoppingItem item) {
  final storedQuantity = item.quantity;
  final storedUnit = item.unit;
  final isSelfEvident = switch ((storedQuantity, storedUnit)) {
    (1.0, null) || (null, MeasurementUnit.piece) => true,
    _ => false,
  };
  if (isSelfEvident) {
    return null;
  }
  final (quantity, unit) = storedQuantity == null
      ? (null, storedUnit)
      : _inFittingUnit(storedQuantity, storedUnit);
  final parts = [
    if (quantity != null)
      formatQuantity(
        quantity,
        decimalSeparator: translations.shoppingList.decimalSeparator,
      ),
    if (unit != null && unit != MeasurementUnit.piece)
      measurementUnitAbbreviation(translations, unit),
  ];
  return parts.isEmpty ? null : parts.join(' ');
}

(double, MeasurementUnit?) _inFittingUnit(
  double quantity,
  MeasurementUnit? unit,
) => switch (unit) {
  MeasurementUnit.kilogram when quantity < 1 => (
    quantity * _metricFactor,
    MeasurementUnit.gram,
  ),
  MeasurementUnit.gram when quantity >= _metricFactor => (
    quantity / _metricFactor,
    MeasurementUnit.kilogram,
  ),
  MeasurementUnit.liter when quantity < 1 => (
    quantity * _metricFactor,
    MeasurementUnit.milliliter,
  ),
  MeasurementUnit.milliliter when quantity >= _metricFactor => (
    quantity / _metricFactor,
    MeasurementUnit.liter,
  ),
  _ => (quantity, unit),
};
