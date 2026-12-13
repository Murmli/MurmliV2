import '../../../../../i18n/strings.g.dart';

String openItemCountLabel(
  Translations translations, {
  required int openCount,
  required int totalCount,
}) {
  final shoppingList = translations.shoppingList;
  if (totalCount == 0) {
    return shoppingList.listEmpty;
  }
  if (openCount == 0) {
    return shoppingList.listAllDone;
  }
  return shoppingList.openItemCount(n: openCount);
}
