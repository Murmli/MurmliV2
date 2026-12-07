import 'shopping_list_summary.dart';

String? neighborListId(
  List<ShoppingListSummary> sortedLists,
  String removedId,
) {
  final removedIndex = sortedLists.indexWhere((list) => list.id == removedId);
  if (removedIndex == -1) {
    return sortedLists.isEmpty ? null : sortedLists.first.id;
  }
  final remainingLists = [...sortedLists]..removeAt(removedIndex);
  if (remainingLists.isEmpty) {
    return null;
  }
  return remainingLists[removedIndex.clamp(0, remainingLists.length - 1)].id;
}
