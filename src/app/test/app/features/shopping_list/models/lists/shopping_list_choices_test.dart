import 'package:app/app/features/shopping_list/models/lists/shopping_list_choices.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:flutter_test/flutter_test.dart';

List<ShoppingListSummary> listsOf({required int owned, int member = 0}) => [
  for (var index = 0; index < owned + member; index++)
    ShoppingListSummary(
      id: 'list-$index',
      name: 'List $index',
      openItemCount: 0,
      itemCount: 0,
      isOwned: index < owned,
      isShared: false,
    ),
];

void main() {
  group('buildShoppingListChoices', () {
    test('one list below the limit of own lists allows creating a list', () {
      final choices = buildShoppingListChoices(
        listsOf(owned: maxOwnListsPerAccount - 1, member: 1),
        null,
      );

      expect((choices.canCreateList, choices.isAtOwnListLimit), (true, false));
    });

    test('lists the account only is a member of do not count', () {
      final choices = buildShoppingListChoices(
        listsOf(owned: maxOwnListsPerAccount - 1, member: 5),
        null,
      );

      expect((choices.canCreateList, choices.isAtOwnListLimit), (true, false));
    });

    test('the limit of own lists forbids creating another list', () {
      final choices = buildShoppingListChoices(
        listsOf(owned: maxOwnListsPerAccount),
        null,
      );

      expect((choices.canCreateList, choices.isAtOwnListLimit), (false, true));
    });

    test('passes the lists and the opened list id through', () {
      final lists = listsOf(owned: 2);

      final choices = buildShoppingListChoices(lists, 'list-1');

      expect((choices.lists, choices.openedListId), (lists, 'list-1'));
    });

    test('keeps a missing opened list id null', () {
      expect(buildShoppingListChoices(const [], null).openedListId, isNull);
    });
  });
}
