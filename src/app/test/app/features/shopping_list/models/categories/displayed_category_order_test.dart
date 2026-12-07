import 'package:app/app/features/shopping_list/models/categories/displayed_category_order.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:flutter_test/flutter_test.dart';

void expectEveryCategoryOnce(List<MarketCategory> order) {
  expect(order, hasLength(MarketCategory.values.length));
  expect(order.toSet(), MarketCategory.values.toSet());
}

void main() {
  group('displayedCategoryOrder', () {
    test('without visible categories keeps the previous order', () {
      final order = displayedCategoryOrder(
        previous: MarketCategory.values,
        visible: [],
      );

      expect(order, MarketCategory.values);
      expectEveryCategoryOnce(order);
    });

    test('puts the visible categories in the given order and keeps hidden ones '
        'after their old predecessor', () {
      final order = displayedCategoryOrder(
        previous: MarketCategory.values,
        visible: [MarketCategory.fruits, MarketCategory.vegetables],
      );

      expect(order.indexOf(MarketCategory.fruits), 0);
      expect(
        order.indexOf(MarketCategory.bakery),
        order.indexOf(MarketCategory.fruits) + 1,
      );
      expect(
        order.indexOf(MarketCategory.fruits),
        lessThan(order.indexOf(MarketCategory.vegetables)),
      );
      expectEveryCategoryOnce(order);
    });

    test('keeps a category that is no longer visible where it stood', () {
      final order = displayedCategoryOrder(
        previous: MarketCategory.values,
        visible: [MarketCategory.vegetables, MarketCategory.bakery],
      );

      expect(order, MarketCategory.values);
      expectEveryCategoryOnce(order);
    });

    test('keeps a hidden category behind the visible one that preceded it '
        'when the visible ones move', () {
      final previous = [
        MarketCategory.dairy,
        MarketCategory.bakery,
        ...MarketCategory.values.where(
          (category) =>
              category != MarketCategory.dairy &&
              category != MarketCategory.bakery,
        ),
      ];

      final order = displayedCategoryOrder(
        previous: previous,
        visible: [MarketCategory.bakery, MarketCategory.dairy],
      );

      expect(
        order.indexOf(MarketCategory.bakery),
        lessThan(order.indexOf(MarketCategory.dairy)),
      );
      expect(
        order.indexOf(MarketCategory.vegetables),
        order.indexOf(MarketCategory.bakery) + 1,
      );
      expectEveryCategoryOnce(order);
    });

    test('places categories the previous order does not name by the default '
        'order', () {
      final order = displayedCategoryOrder(
        previous: [MarketCategory.fruits, MarketCategory.vegetables],
        visible: [MarketCategory.vegetables],
      );

      expect(order.first, MarketCategory.fruits);
      expect(order[1], MarketCategory.bakery);
      expect(
        order.indexOf(MarketCategory.fruits),
        lessThan(order.indexOf(MarketCategory.vegetables)),
      );
      expectEveryCategoryOnce(order);
    });

    test('returns the previous order for visible categories in the same '
        'relative order', () {
      final previous = MarketCategory.values.reversed.toList();

      final order = displayedCategoryOrder(
        previous: previous,
        visible: [MarketCategory.petFood, MarketCategory.dairy],
      );

      expect(order, previous);
      expectEveryCategoryOnce(order);
    });

    test('applied to its own result with the same visible list returns the '
        'same order', () {
      final visible = [
        MarketCategory.sweets,
        MarketCategory.vegetables,
        MarketCategory.frozen,
      ];
      final first = displayedCategoryOrder(
        previous: MarketCategory.values,
        visible: visible,
      );

      final second = displayedCategoryOrder(previous: first, visible: visible);

      expect(second, first);
      expectEveryCategoryOnce(second);
    });
  });
}
