import 'package:dart_mappable/dart_mappable.dart';

import '../sharing/members/shopping_list_member.dart';

part 'shopping_item_last_change.mapper.dart';

@MappableEnum()
enum LastChangeDay { today, yesterday, other }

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
  }) {
    final localTime = changedAt.toLocal();
    return ShoppingItemLastChange(
      person: person,
      localTime: localTime,
      day: switch (_calendarDayOf(now.toLocal())
          .difference(_calendarDayOf(localTime))
          .inDays) {
        0 => LastChangeDay.today,
        1 => LastChangeDay.yesterday,
        _ => LastChangeDay.other,
      },
    );
  }

  final ShoppingListMember person;
  final DateTime localTime;
  final LastChangeDay day;

  /// In UTC, where every day has 24 hours.
  static DateTime _calendarDayOf(DateTime localTime) =>
      DateTime.utc(localTime.year, localTime.month, localTime.day);
}
