import '../../../../../../i18n/strings.g.dart';

String shoppingListMemberName(Translations translations, String name) =>
    name.trim().isEmpty
    ? translations.shoppingList.sharing.members.unnamed
    : name;
