import 'package:app/app/features/shopping_list/models/items/shopping_item_last_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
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
  // The day after the start of summer time in Germany, which has 23 hours.
  final now = DateTime(2026, 3, 30, 0, 30);

  for (final (description, changedAt, day) in [
    ('the first minute of the day', DateTime(2026, 3, 30), LastChangeDay.today),
    (
      'the last minute of the day before',
      DateTime(2026, 3, 29, 23, 59),
      LastChangeDay.yesterday,
    ),
    (
      'the first minute of the day before',
      DateTime(2026, 3, 29),
      LastChangeDay.yesterday,
    ),
    (
      'the last minute two days before',
      DateTime(2026, 3, 28, 23, 59),
      LastChangeDay.other,
    ),
    ('the next day', DateTime(2026, 3, 31), LastChangeDay.other),
  ]) {
    test('a change in $description counts as ${day.name}', () {
      final lastChange = ShoppingItemLastChange.of(
        person: _anna,
        changedAt: changedAt.toUtc(),
        now: now.toUtc(),
      );

      expect((lastChange.localTime, lastChange.day), (changedAt, day));
    });
  }
}
