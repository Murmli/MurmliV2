import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/items/quantity_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingItem _item({double? quantity, String? unitKey}) => ShoppingItem(
  id: 'item',
  listId: 'list',
  name: 'Milk',
  quantity: quantity,
  unitKey: unitKey,
  category: MarketCategory.dairy,
  checked: false,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: null,
);

void main() {
  final german = AppLocale.de.buildSync();
  late final Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  group('quantityLabel', () {
    test('joins number and unit with the separator of the language', () {
      final item = _item(quantity: 1.5, unitKey: 'liter');

      expect(quantityLabel(german, item), '1,5 l');
      expect(quantityLabel(english, item), '1.5 l');
    });

    test('shows a whole quantity without decimals', () {
      expect(
        quantityLabel(german, _item(quantity: 200, unitKey: 'gram')),
        '200 g',
      );
    });

    test('shows the number only without a unit', () {
      expect(quantityLabel(german, _item(quantity: 2)), '2');
    });

    test('shows the abbreviation only without a quantity', () {
      final item = _item(unitKey: 'kilogram');

      expect(quantityLabel(german, item), 'kg');
      expect(quantityLabel(english, item), 'kg');
    });

    test('shows a quantity of one with its unit', () {
      expect(
        quantityLabel(german, _item(quantity: 1, unitKey: 'kilogram')),
        '1 kg',
      );
    });

    test('shows only the number for pieces', () {
      final item = _item(quantity: 2, unitKey: 'piece');

      expect(quantityLabel(german, item), '2');
      expect(quantityLabel(english, item), '2');
    });

    test('gives no label for a quantity of one without a unit', () {
      expect(quantityLabel(german, _item(quantity: 1)), isNull);
    });

    test('gives no label for pieces without a quantity', () {
      expect(quantityLabel(german, _item(unitKey: 'piece')), isNull);
      expect(quantityLabel(english, _item(unitKey: 'piece')), isNull);
    });

    test('shows the number only for a unit key this version does not know', () {
      expect(quantityLabel(german, _item(quantity: 3, unitKey: 'bunch')), '3');
    });

    test('gives no label without quantity and unit', () {
      expect(quantityLabel(german, _item()), isNull);
    });

    test('gives no label for an unknown unit key without a quantity', () {
      expect(quantityLabel(german, _item(unitKey: 'bunch')), isNull);
    });

    test('shows less than a kilogram in grams', () {
      expect(
        quantityLabel(german, _item(quantity: 0.125, unitKey: 'kilogram')),
        '125 g',
      );
    });

    test('shows a thousand grams or more in kilograms', () {
      expect(
        quantityLabel(german, _item(quantity: 1500, unitKey: 'gram')),
        '1,5 kg',
      );
      expect(
        quantityLabel(english, _item(quantity: 1500, unitKey: 'gram')),
        '1.5 kg',
      );
      expect(
        quantityLabel(german, _item(quantity: 1000, unitKey: 'gram')),
        '1 kg',
      );
    });

    test('shows less than a liter in milliliters without float residue', () {
      expect(
        quantityLabel(german, _item(quantity: 0.2, unitKey: 'liter')),
        '200 ml',
      );
      expect(
        quantityLabel(german, _item(quantity: 0.1234, unitKey: 'liter')),
        '123,4 ml',
      );
    });

    test('shows a thousand milliliters or more in liters', () {
      expect(
        quantityLabel(german, _item(quantity: 1000, unitKey: 'milliliter')),
        '1 l',
      );
    });

    test('keeps quantities that already fit their unit', () {
      expect(
        quantityLabel(german, _item(quantity: 2, unitKey: 'kilogram')),
        '2 kg',
      );
      expect(
        quantityLabel(german, _item(quantity: 500, unitKey: 'gram')),
        '500 g',
      );
      expect(
        quantityLabel(german, _item(quantity: 1.5, unitKey: 'liter')),
        '1,5 l',
      );
      expect(
        quantityLabel(german, _item(quantity: 500, unitKey: 'milliliter')),
        '500 ml',
      );
    });
  });
}
