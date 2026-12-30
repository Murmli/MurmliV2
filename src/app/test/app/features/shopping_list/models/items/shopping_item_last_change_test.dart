import 'package:app/app/features/shopping_list/models/items/shopping_item_last_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/models/time/relative_day.dart';
import 'package:flutter_test/flutter_test.dart';

const _anna = ShoppingListMember(
  id: 'anna',
  name: 'Anna',
  isOwner: false,
  isOwn: false,
  isOwnershipOffered: false,
  colorIndex: 0,
);

void main() {
  test('a change keeps its local time and its day as seen from now', () {
    final changedAt = DateTime(2026, 3, 29, 23, 59);

    final lastChange = ShoppingItemLastChange.of(
      person: _anna,
      changedAt: changedAt.toUtc(),
      now: DateTime(2026, 3, 30, 0, 30).toUtc(),
    );

    expect(
      (lastChange.localTime, lastChange.day),
      (changedAt, RelativeDay.yesterday),
    );
  });
}
