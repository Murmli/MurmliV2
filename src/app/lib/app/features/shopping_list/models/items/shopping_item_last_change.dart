import 'package:dart_mappable/dart_mappable.dart';

import '../sharing/members/shopping_list_member.dart';
import '../time/relative_day.dart';

part 'shopping_item_last_change.mapper.dart';

@MappableClass()
class ShoppingItemLastChange with ShoppingItemLastChangeMappable {
  const ShoppingItemLastChange({
    required this.person,
    required this.localTime,
    required this.day,
  });

  factory ShoppingItemLastChange.of({
    required ShoppingListMember person,
    required DateTime changedAt,
    required DateTime now,
  }) => ShoppingItemLastChange(
    person: person,
    localTime: changedAt.toLocal(),
    day: relativeDayOf(changedAt, now: now),
  );

  final ShoppingListMember person;
  final DateTime localTime;
  final RelativeDay day;
}
