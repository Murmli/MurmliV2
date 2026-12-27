import 'package:app/app/features/shopping_list/models/lists/list_neighbor.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:flutter_test/flutter_test.dart';

List<ShoppingListSummary> listsOf(List<String> ids) => [
  for (final id in ids)
    ShoppingListSummary(
      id: id,
      name: id,
      openItemCount: 0,
      itemCount: 0,
      isOwned: true,
      isShared: false,
    ),
];

void main() {
  test('neighborListId removing a middle list returns the following one', () {
    expect(neighborListId(listsOf(['a', 'b', 'c']), 'b'), 'c');
  });

  test('neighborListId removing the last list returns the previous one', () {
    expect(neighborListId(listsOf(['a', 'b', 'c']), 'c'), 'b');
  });

  test('neighborListId removing the first list returns the following one', () {
    expect(neighborListId(listsOf(['a', 'b', 'c']), 'a'), 'b');
  });

  test('neighborListId removing the only list returns null', () {
    expect(neighborListId(listsOf(['a']), 'a'), isNull);
  });

  test('neighborListId without any list returns null', () {
    expect(neighborListId(const [], 'a'), isNull);
  });

  test('neighborListId for an id outside the order returns the first list', () {
    expect(neighborListId(listsOf(['a', 'b']), 'x'), 'a');
  });
}
