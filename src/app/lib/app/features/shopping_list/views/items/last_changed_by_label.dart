import '../../../../../i18n/strings.g.dart';
import '../../models/sharing/members/shopping_list_member.dart';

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
