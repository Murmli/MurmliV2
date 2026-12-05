import 'package:dart_mappable/dart_mappable.dart';

part 'measurement_unit.mapper.dart';

@MappableEnum()
enum MeasurementUnit {
  gram('gram'),
  kilogram('kilogram'),
  milliliter('milliliter'),
  liter('liter'),
  piece('piece'),
  tablespoon('tablespoon'),
  teaspoon('teaspoon'),
  pinch('pinch'),
  slice('slice'),
  can('can'),
  package('package');

  const MeasurementUnit(this.key);

  final String key;

  static final _byKey = {for (final unit in values) unit.key: unit};

  static MeasurementUnit? fromKey(String key) => _byKey[key];
}
