import 'dart:async';

import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = MockShoppingItemParser(delay: Duration.zero);

  Future<List<NewShoppingItem>> parse(String text) =>
      parser.parse(text, language: 'de');

  group('fixed inputs', () {
    test('2 liter of milk is matched trimmed and case-insensitively', () async {
      expect(await parse('  2 Liter MILCH '), const [
        NewShoppingItem(
          name: 'Milch',
          quantity: 2,
          unit: MeasurementUnit.liter,
          category: MarketCategory.dairy,
        ),
      ]);
    });

    test('a bag of milk with a typo becomes one liter of milk', () async {
      expect(await parse('ein Beutel Mich'), const [
        NewShoppingItem(
          name: 'Milch',
          quantity: 1,
          unit: MeasurementUnit.liter,
          category: MarketCategory.dairy,
        ),
      ]);
    });

    test('500g minced meat carries the exact quantity in grams', () async {
      expect(await parse('500g Hackfleisch'), const [
        NewShoppingItem(
          name: 'Hackfleisch',
          quantity: 500,
          unit: MeasurementUnit.gram,
          category: MarketCategory.meatAndFish,
        ),
      ]);
    });

    test('bananas, bread and tomatoes become three items without '
        'quantity and unit', () async {
      expect(await parse('Bananen, Brot und Tomaten'), const [
        NewShoppingItem(name: 'Bananen', category: MarketCategory.fruits),
        NewShoppingItem(name: 'Brot', category: MarketCategory.bakery),
        NewShoppingItem(name: 'Tomaten', category: MarketCategory.vegetables),
      ]);
    });
  });

  test('any other text becomes one miscellaneous item named with the trimmed '
      'text and is not split at commas or und', () async {
    expect(await parse(' Käse, Wurst und Brot '), const [
      NewShoppingItem(
        name: 'Käse, Wurst und Brot',
        category: MarketCategory.miscellaneous,
      ),
    ]);
  });

  test('the answer arrives only after the delay', () {
    fakeAsync((async) {
      const delayedParser = MockShoppingItemParser(
        delay: Duration(milliseconds: 900),
      );
      var completed = false;
      unawaited(
        delayedParser
            .parse('2 Liter Milch', language: 'de')
            .then((_) => completed = true),
      );

      async.elapse(const Duration(milliseconds: 899));
      expect(completed, isFalse);

      async.elapse(const Duration(milliseconds: 1));
      expect(completed, isTrue);
    });
  });
}
