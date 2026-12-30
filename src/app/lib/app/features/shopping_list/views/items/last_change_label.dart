import '../../../../../i18n/strings.g.dart';
import '../../models/items/shopping_item_last_change.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../../models/time/relative_day.dart';

String lastChangedByLabel(
  Translations translations,
  ShoppingListMember person,
) {
  final texts = translations.shoppingList.item.lastChange;
  if (person.isOwn) {
    return texts.byYou;
  }
  return texts.by(
    name: person.name.trim().isEmpty ? texts.unnamedPerson : person.name,
  );
}

String lastChangeLabel(
  Translations translations,
  ShoppingItemLastChange lastChange,
) {
  final ShoppingItemLastChange(:person, :localTime, :day) = lastChange;
  final texts = translations.shoppingList.item.lastChange;
  final change = lastChangedByLabel(translations, person);
  return switch (day) {
    RelativeDay.today => texts.today(change: change, time: localTime),
    RelativeDay.yesterday => texts.yesterday(change: change, time: localTime),
    RelativeDay.other => texts.otherDay(
      change: change,
      date: localTime,
      time: localTime,
    ),
  };
}
