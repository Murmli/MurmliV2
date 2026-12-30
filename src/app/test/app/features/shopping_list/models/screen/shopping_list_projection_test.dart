import 'package:app/app/features/shopping_list/models/categories/category_order.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingItem itemOf(
  String id, {
  MarketCategory category = MarketCategory.miscellaneous,
  bool checked = false,
  int changedAt = 0,
}) => ShoppingItem(
  id: id,
  listId: 'a',
  name: 'name $id',
  quantity: null,
  unitKey: null,
  category: category,
  checked: checked,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.fromMillisecondsSinceEpoch(0),
  changedAt: DateTime.fromMillisecondsSinceEpoch(changedAt),
  changedBy: null,
  recipeLink: null,
);

const listA = ShoppingListSummary(
  id: 'a',
  name: 'Weekly',
  openItemCount: 0,
  itemCount: 0,
  isOwned: true,
  isShared: false,
);

final defaultOrder = resolveCategoryOrder(const []);

ShoppingListScreenState project({
  List<ShoppingListSummary>? lists = const [listA],
  String? openedListId = 'a',
  List<ShoppingItem>? items = const [],
  List<MarketCategory>? categoryOrder,
  bool checkedExpanded = false,
  Set<String> heldItemIds = const {},
}) => buildShoppingListScreenState(
  lists: lists,
  openedListId: openedListId,
  items: items,
  categoryOrder: categoryOrder ?? defaultOrder,
  checkedExpanded: checkedExpanded,
  collapsedCategories: const {},
  heldItemIds: heldItemIds,
);

ShoppingListScreenOpened openedOf(ShoppingListScreenState state) =>
    state as ShoppingListScreenOpened;

void main() {
  group('buildShoppingListScreenState', () {
    test('lists not ready returns loading', () {
      expect(project(lists: null), isA<ShoppingListScreenLoading>());
    });

    test('ready lists without any list returns noList', () {
      expect(
        project(lists: const [], openedListId: null),
        isA<ShoppingListScreenNoList>(),
      );
    });

    test('no opened list while lists exist returns loading', () {
      expect(project(openedListId: null), isA<ShoppingListScreenLoading>());
    });

    test('opened list outside the lists returns loading', () {
      expect(project(openedListId: 'x'), isA<ShoppingListScreenLoading>());
    });

    test('items without a value return loading', () {
      expect(project(items: null), isA<ShoppingListScreenLoading>());
    });

    test('category order without a value returns loading', () {
      expect(
        buildShoppingListScreenState(
          lists: const [listA],
          openedListId: 'a',
          items: const [],
          categoryOrder: null,
          checkedExpanded: false,
          collapsedCategories: const {},
          heldItemIds: const {},
        ),
        isA<ShoppingListScreenLoading>(),
      );
    });

    test('open items are grouped by the category order of the account', () {
      final state = openedOf(
        project(
          items: [
            itemOf('d1', category: MarketCategory.dairy),
            itemOf('b1', category: MarketCategory.bakery),
          ],
          categoryOrder: resolveCategoryOrder(['dairy', 'bakery']),
        ),
      );

      expect(
        [for (final group in state.groups) group.category],
        [MarketCategory.dairy, MarketCategory.bakery],
      );
    });

    test('categories without open items have no group', () {
      final state = openedOf(
        project(
          items: [
            itemOf('d1', category: MarketCategory.dairy),
            itemOf('c1', category: MarketCategory.bakery, checked: true),
          ],
        ),
      );

      expect(
        [for (final group in state.groups) group.category],
        [MarketCategory.dairy],
      );
    });

    test('items inside a group keep the repository order', () {
      final state = openedOf(
        project(
          items: [
            itemOf('d3', category: MarketCategory.dairy),
            itemOf('d1', category: MarketCategory.dairy),
            itemOf('d2', category: MarketCategory.dairy),
          ],
        ),
      );

      expect(
        [for (final item in state.groups.single.items) item.id],
        ['d3', 'd1', 'd2'],
      );
    });

    test('a group holds only the open items of its category', () {
      final state = openedOf(
        project(
          items: [
            itemOf('d1', category: MarketCategory.dairy),
            itemOf('d2', category: MarketCategory.dairy),
            itemOf('d3', category: MarketCategory.dairy, checked: true),
          ],
        ),
      );

      expect(
        [for (final item in state.groups.single.items) item.id],
        ['d1', 'd2'],
      );
    });

    test('checked items come out latest change first', () {
      final state = openedOf(
        project(
          items: [
            itemOf('c1', checked: true, changedAt: 10),
            itemOf('c2', checked: true, changedAt: 30),
            itemOf('c3', checked: true, changedAt: 20),
          ],
        ),
      );

      expect(
        [for (final item in state.checkedItems) item.id],
        ['c2', 'c3', 'c1'],
      );
    });

    test('checked items with equal change time sort by id ascending', () {
      final state = openedOf(
        project(
          items: [
            itemOf('c2', checked: true, changedAt: 10),
            itemOf('c1', checked: true, changedAt: 10),
          ],
        ),
      );

      expect([for (final item in state.checkedItems) item.id], ['c1', 'c2']);
    });

    test('counts open, checked and total items', () {
      final state = openedOf(
        project(
          items: [itemOf('o1'), itemOf('o2'), itemOf('c1', checked: true)],
        ),
      );

      expect(
        (state.openItemCount, state.checkedItemCount, state.totalItemCount),
        (2, 1, 3),
      );
    });

    test('a held checked item stays in its group and counts as checked', () {
      final state = openedOf(
        project(
          items: [
            itemOf('d1', category: MarketCategory.dairy),
            itemOf('d2', category: MarketCategory.dairy, checked: true),
            itemOf('c1', checked: true),
          ],
          heldItemIds: {'d2'},
        ),
      );

      expect(
        [for (final item in state.groups.single.items) item.id],
        ['d1', 'd2'],
      );
      expect([for (final item in state.checkedItems) item.id], ['c1']);
      expect((state.openItemCount, state.checkedItemCount), (1, 2));
    });

    test('held ids of unchecked or missing items change nothing', () {
      final state = openedOf(
        project(
          items: [itemOf('o1'), itemOf('c1', checked: true)],
          heldItemIds: {'o1', 'missing'},
        ),
      );

      expect([for (final item in state.groups.single.items) item.id], ['o1']);
      expect([for (final item in state.checkedItems) item.id], ['c1']);
      expect((state.openItemCount, state.checkedItemCount), (1, 1));
    });

    test('carries the list identity, the name and the checked state', () {
      final state = openedOf(
        project(
          lists: const [
            ShoppingListSummary(
              id: 'a',
              name: '',
              openItemCount: 0,
              itemCount: 0,
              isOwned: false,
              isShared: false,
            ),
          ],
          checkedExpanded: true,
        ),
      );

      expect(
        (state.listId, state.name, state.isOwned, state.checkedExpanded),
        ('a', '', false, true),
      );
    });
  });
}
