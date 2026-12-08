import '../../../../../i18n/strings.g.dart';
import '../../models/items/measurement_unit.dart';

String measurementUnitAbbreviation(
  Translations translations,
  MeasurementUnit unit,
) {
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

String measurementUnitName(Translations translations, MeasurementUnit unit) {
  final units = translations.shoppingList.units;
  return switch (unit) {
    MeasurementUnit.gram => units.gram.name,
    MeasurementUnit.kilogram => units.kilogram.name,
    MeasurementUnit.milliliter => units.milliliter.name,
    MeasurementUnit.liter => units.liter.name,
    MeasurementUnit.piece => units.piece.name,
    MeasurementUnit.tablespoon => units.tablespoon.name,
    MeasurementUnit.teaspoon => units.teaspoon.name,
    MeasurementUnit.pinch => units.pinch.name,
    MeasurementUnit.slice => units.slice.name,
    MeasurementUnit.can => units.can.name,
    MeasurementUnit.package => units.package.name,
  };
}
