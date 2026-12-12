import '../../../../../i18n/strings.g.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/quantity_format.dart';
import '../../models/items/shopping_item.dart';
import 'measurement_unit_text.dart';

String? quantityLabel(Translations translations, ShoppingItem item) {
  final quantity = item.quantity;
  final unit = item.unit;
  final isSelfEvident = switch ((quantity, unit)) {
    (1.0, null) || (null, MeasurementUnit.piece) => true,
    _ => false,
  };
  if (isSelfEvident) {
    return null;
  }
  final parts = [
    if (quantity != null)
      formatQuantity(
        quantity,
        decimalSeparator: translations.shoppingList.decimalSeparator,
      ),
    if (unit != null) measurementUnitAbbreviation(translations, unit),
  ];
  return parts.isEmpty ? null : parts.join(' ');
}
