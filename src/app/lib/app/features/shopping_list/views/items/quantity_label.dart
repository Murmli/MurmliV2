import '../../../../../i18n/strings.g.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/quantity_format.dart';
import '../../models/items/shopping_item.dart';

String? quantityLabel(ShoppingItem item, Translations translations) {
  final quantity = item.quantity;
  final unit = item.unit;
  final parts = [
    if (quantity != null)
      formatQuantity(
        quantity,
        decimalSeparator: translations.shoppingList.decimalSeparator,
      ),
    if (unit != null) _abbreviation(translations, unit),
  ];
  return parts.isEmpty ? null : parts.join(' ');
}

String _abbreviation(Translations translations, MeasurementUnit unit) {
  final units = translations.shoppingList.units;
  return switch (unit) {
    MeasurementUnit.gram => units.gram.abbreviation,
    MeasurementUnit.kilogram => units.kilogram.abbreviation,
    MeasurementUnit.milliliter => units.milliliter.abbreviation,
    MeasurementUnit.liter => units.liter.abbreviation,
    MeasurementUnit.piece => units.piece.abbreviation,
    MeasurementUnit.tablespoon => units.tablespoon.abbreviation,
    MeasurementUnit.teaspoon => units.teaspoon.abbreviation,
    MeasurementUnit.pinch => units.pinch.abbreviation,
    MeasurementUnit.slice => units.slice.abbreviation,
    MeasurementUnit.can => units.can.abbreviation,
    MeasurementUnit.package => units.package.abbreviation,
  };
}
