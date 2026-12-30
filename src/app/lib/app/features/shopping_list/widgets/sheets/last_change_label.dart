import '../../../../../i18n/strings.g.dart';
import '../../../../core/time/relative_day.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../../views/items/last_changed_by_label.dart';

String lastChangeLabel(
  Translations translations, {
  required ShoppingListMember person,
  required DateTime changedAt,
  required DateTime now,
}) {
  final texts = translations.shoppingList.item.lastChange;
  final change = lastChangedByLabel(translations, person);
  final localTime = changedAt.toLocal();
  return switch (relativeDayOf(changedAt, now: now)) {
    RelativeDay.today => texts.today(change: change, time: localTime),
    RelativeDay.yesterday => texts.yesterday(change: change, time: localTime),
    RelativeDay.other => texts.otherDay(
      change: change,
      date: localTime,
      time: localTime,
    ),
  };
}
