import 'dart:convert';
import 'dart:io';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final catalog = jsonDecode(
    File('../sync-cases/shopping/catalog.json').readAsStringSync(),
  ) as Map<String, Object?>;

  test('MarketCategory keys equal the categories of the catalog', () {
    expect([
      for (final category in MarketCategory.values) category.key,
    ], unorderedEquals(catalog['categories']! as List<Object?>));
  });

  test('MeasurementUnit keys equal the units of the catalog', () {
    expect([
      for (final unit in MeasurementUnit.values) unit.key,
    ], unorderedEquals(catalog['units']! as List<Object?>));
  });

  test('MarketCategory.fromKey of an unknown key returns null', () {
    expect(MarketCategory.fromKey('toys'), isNull);
  });

  test('MeasurementUnit.fromKey of an unknown key returns null', () {
    expect(MeasurementUnit.fromKey('toys'), isNull);
  });

  test('MarketCategory declares the default order', () {
    expect(
      [for (final category in MarketCategory.values) category.key],
      [
        'vegetables',
        'fruits',
        'bakery',
        'refrigerated',
        'dairy',
        'meatAndFish',
        'grainsAndPasta',
        'cannedGoods',
        'brothsAndSauces',
        'spices',
        'vinegarAndOils',
        'bakingAndCooking',
        'cerealsAndMuesli',
        'nuts',
        'snacks',
        'sweets',
        'beverages',
        'householdGoods',
        'personalCare',
        'petFood',
        'frozen',
        'miscellaneous',
      ],
    );
  });
}
