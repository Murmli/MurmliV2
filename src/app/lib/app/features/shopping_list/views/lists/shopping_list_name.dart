import '../../../../../i18n/strings.g.dart';

String shoppingListDisplayName(Translations translations, String name) =>
    name.isEmpty ? translations.shoppingList.defaultName : name;
