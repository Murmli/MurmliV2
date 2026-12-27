import 'package:app/app/features/shopping_list/models/lists/list_recency_order.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingListSummary _list(String id, String name) => ShoppingListSummary(
  id: id,
  name: name,
  openItemCount: 0,
  itemCount: 0,
  isOwned: true,
  isShared: false,
);

void main() {
  final lists = [
    _list('alpha', 'Alpha'),
    _list('beta', 'Beta'),
    _list('gamma', 'gamma'),
    _list('delta', 'Delta'),
  ];

  List<String> orderedIds(Map<String, DateTime> openedTimes) => [
    for (final list in sortByRecentlyOpened(lists, openedTimes)) list.id,
  ];

  group('sortByRecentlyOpened', () {
    test('puts the most recently opened list first', () {
      expect(
        orderedIds({
          'beta': DateTime.utc(2026, 12, 1),
          'gamma': DateTime.utc(2026, 12, 3),
          'alpha': DateTime.utc(2026, 12, 2),
        }),
        ['gamma', 'alpha', 'beta', 'delta'],
      );
    });

    test('lists never opened on this device follow by name', () {
      expect(orderedIds({'delta': DateTime.utc(2026, 12, 1)}), [
        'delta',
        'alpha',
        'beta',
        'gamma',
      ]);
    });

    test('without any opened list orders by name', () {
      expect(orderedIds(const {}), ['alpha', 'beta', 'delta', 'gamma']);
    });

    test('lists opened at the same time follow by name', () {
      final openedAt = DateTime.utc(2026, 12, 1);

      expect(orderedIds({'gamma': openedAt, 'beta': openedAt}), [
        'beta',
        'gamma',
        'alpha',
        'delta',
      ]);
    });
  });
}
