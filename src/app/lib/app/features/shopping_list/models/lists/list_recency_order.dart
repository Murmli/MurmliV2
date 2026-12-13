import 'list_name_order.dart';
import 'shopping_list_summary.dart';

/// Orders [lists] by when this device last opened them, most recent first;
/// lists without a time in [openedTimes] follow by name.
List<ShoppingListSummary> sortByRecentlyOpened(
  List<ShoppingListSummary> lists,
  Map<String, DateTime> openedTimes,
) => [...lists]
  ..sort((first, second) {
    final firstOpenedAt = openedTimes[first.id];
    final secondOpenedAt = openedTimes[second.id];
    return switch ((firstOpenedAt, secondOpenedAt)) {
      (null, null) => compareListNames(first, second),
      (null, _) => 1,
      (_, null) => -1,
      (final firstTime?, final secondTime?) => switch (secondTime.compareTo(
        firstTime,
      )) {
        0 => compareListNames(first, second),
        final byRecency => byRecency,
      },
    };
  });
