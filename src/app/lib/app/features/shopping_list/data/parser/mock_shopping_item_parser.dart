import '../../models/categories/market_category.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/new_shopping_item.dart';
import 'shopping_item_parser.dart';

class MockShoppingItemParser implements ShoppingItemParser {
  const MockShoppingItemParser({required this.delay});

  final Duration delay;

  @override
  Future<List<NewShoppingItem>> parse(
    String text, {
    required String language,
  }) async {
    await Future<void>.delayed(delay);
    return switch (text.trim().toLowerCase()) {
      '2 liter milch' => const [
        NewShoppingItem(
          name: 'Milch',
          quantity: 2,
          unit: MeasurementUnit.liter,
          category: MarketCategory.dairy,
        ),
      ],
      'ein beutel mich' => const [
        NewShoppingItem(
          name: 'Milch',
          quantity: 1,
          unit: MeasurementUnit.liter,
          category: MarketCategory.dairy,
        ),
      ],
      '500g hackfleisch' => const [
        NewShoppingItem(
          name: 'Hackfleisch',
          quantity: 500,
          unit: MeasurementUnit.gram,
          category: MarketCategory.meatAndFish,
        ),
      ],
      'bananen, brot und tomaten' => const [
        NewShoppingItem(name: 'Bananen', category: MarketCategory.fruits),
        NewShoppingItem(name: 'Brot', category: MarketCategory.bakery),
        NewShoppingItem(name: 'Tomaten', category: MarketCategory.vegetables),
      ],
      _ => [
        NewShoppingItem(
          name: text.trim(),
          category: MarketCategory.miscellaneous,
        ),
      ],
    };
  }
}
