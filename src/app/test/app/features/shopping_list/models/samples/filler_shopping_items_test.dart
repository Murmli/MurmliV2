import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/samples/filler_shopping_items.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final translations = AppLocale.de.buildSync();

  test('numbers the names from the start number', () {
    final fillers = fillerShoppingItems(
      translations,
      startNumber: 998,
      count: 3,
    );

    expect(
      [for (final filler in fillers) filler.item.name],
      ['Testartikel 998', 'Testartikel 999', 'Testartikel 1000'],
    );
  });

  test('a count of 0 gives no items', () {
    expect(
      fillerShoppingItems(translations, startNumber: 1, count: 0),
      isEmpty,
    );
  });

  test('1000 items cover all categories with 50 checked ones', () {
    final fillers = fillerShoppingItems(
      translations,
      startNumber: 1,
      count: 1000,
    );

    expect(fillers, hasLength(1000));
    expect(
      {for (final filler in fillers) filler.item.category},
      {...MarketCategory.values},
    );
    expect(fillers.where((filler) => filler.checked), hasLength(50));
  });

  test('two calls give equal lists', () {
    expect(
      fillerShoppingItems(translations, startNumber: 1, count: 100),
      fillerShoppingItems(translations, startNumber: 1, count: 100),
    );
  });
}
