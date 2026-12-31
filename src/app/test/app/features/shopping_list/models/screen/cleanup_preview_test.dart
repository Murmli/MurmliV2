import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/categories/shopping_category_group.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_scope.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingItem itemOf(String id, MarketCategory category) => ShoppingItem(
  id: id,
  listId: 'a',
  name: 'name $id',
  quantity: null,
  unitKey: null,
  category: category,
  checked: false,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.fromMillisecondsSinceEpoch(0),
  changedAt: DateTime.fromMillisecondsSinceEpoch(0),
  changedBy: null,
  recipeLink: null,
);

ShoppingListScreenOpened stateOf({
  List<ShoppingCategoryGroup> groups = const [],
  List<ShoppingItem> checkedItems = const [],
}) => ShoppingListScreenOpened(
  listId: 'a',
  name: 'Weekly',
  isOwned: true,
  isShared: false,
  groups: groups,
  checkedItems: checkedItems,
  checkedExpanded: false,
  collapsedCategories: const {},
  openItemCount: groups.fold(0, (sum, group) => sum + group.items.length),
  checkedItemCount: checkedItems.length,
);

void main() {
  List<String> checkedIdsOf(ShoppingListScreenOpened state) => [
    for (final item in cleanupItemsOf(state, CleanupScope.checkedOnly)) item.id,
  ];

  group('cleanupItemsOf checkedOnly', () {
    test('takes the checked section in its order', () {
      expect(
        checkedIdsOf(
          stateOf(
            checkedItems: [
              itemOf('c2', MarketCategory.dairy),
              itemOf('c1', MarketCategory.bakery),
            ],
          ),
        ),
        ['c2', 'c1'],
      );
    });

    test('takes checked items still held in their group first', () {
      final itemIds = checkedIdsOf(
        stateOf(
          groups: [
            ShoppingCategoryGroup(
              category: MarketCategory.dairy,
              items: [
                itemOf('d1', MarketCategory.dairy),
                itemOf('d2', MarketCategory.dairy).copyWith(checked: true),
              ],
            ),
          ],
          checkedItems: [itemOf('c1', MarketCategory.bakery)],
        ),
      );

      expect(itemIds, ['d2', 'c1']);
    });

    test('is empty without checked items', () {
      final itemIds = checkedIdsOf(
        stateOf(
          groups: [
            ShoppingCategoryGroup(
              category: MarketCategory.dairy,
              items: [itemOf('d1', MarketCategory.dairy)],
            ),
          ],
        ),
      );

      expect(itemIds, isEmpty);
    });
  });

  group('buildCleanupPreview', () {
    test('takes the open items by category, then the checked section', () {
      final preview = buildCleanupPreview(
        stateOf(
          groups: [
            ShoppingCategoryGroup(
              category: MarketCategory.bakery,
              items: [itemOf('b1', MarketCategory.bakery)],
            ),
            ShoppingCategoryGroup(
              category: MarketCategory.dairy,
              items: [itemOf('d1', MarketCategory.dairy)],
            ),
          ],
          checkedItems: [itemOf('c1', MarketCategory.vegetables)],
        ),
      );

      expect(preview?.listId, 'a');
      expect(preview?.itemIds, ['b1', 'd1', 'c1']);
      expect(preview?.names, ['name b1', 'name d1', 'name c1']);
    });

    test('with more than three items names none of them', () {
      final preview = buildCleanupPreview(
        stateOf(
          groups: [
            ShoppingCategoryGroup(
              category: MarketCategory.dairy,
              items: [
                for (final id in ['d1', 'd2', 'd3', 'd4'])
                  itemOf(id, MarketCategory.dairy),
              ],
            ),
          ],
        ),
      );

      expect(preview?.count, 4);
      expect(preview?.names, isEmpty);
    });

    test('with exactly three items names all of them', () {
      final preview = buildCleanupPreview(
        stateOf(
          checkedItems: [
            for (final id in ['c1', 'c2', 'c3'])
              itemOf(id, MarketCategory.nuts),
          ],
        ),
      );

      expect(preview?.names, ['name c1', 'name c2', 'name c3']);
    });

    test('on a list without items returns null', () {
      expect(buildCleanupPreview(stateOf()), isNull);
    });
  });
}
