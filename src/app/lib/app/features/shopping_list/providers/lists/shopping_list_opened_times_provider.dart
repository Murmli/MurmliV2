import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/storage/preference_keys.dart';
import '../../../../core/storage/shared_preferences_provider.dart';
import '../../../../core/time/clock_provider.dart';

part 'shopping_list_opened_times_provider.g.dart';

/// When this device last opened each list, by list id; never synced.
@Riverpod(keepAlive: true)
class ShoppingListOpenedTimes extends _$ShoppingListOpenedTimes {
  @override
  Map<String, DateTime> build() {
    final storedTimes = ref
        .watch(sharedPreferencesProvider)
        .getString(PreferenceKeys.shoppingListOpenedTimes);
    if (storedTimes == null) {
      return const {};
    }
    return {
      for (final MapEntry(key: listId, value: milliseconds)
          in (jsonDecode(storedTimes) as Map<String, dynamic>).entries)
        listId: DateTime.fromMillisecondsSinceEpoch(
          milliseconds as int,
          isUtc: true,
        ),
    };
  }

  /// Drops the times of lists missing from [existingListIds].
  Future<void> record(String listId, Iterable<String> existingListIds) async {
    final remainingListIds = existingListIds.toSet();
    final openedTimes = {
      for (final MapEntry(key: storedListId, value: openedAt) in state.entries)
        if (remainingListIds.contains(storedListId)) storedListId: openedAt,
      listId: ref.read(appClockProvider).now().toUtc(),
    };
    state = openedTimes;
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          PreferenceKeys.shoppingListOpenedTimes,
          jsonEncode({
            for (final MapEntry(key: storedListId, value: openedAt)
                in openedTimes.entries)
              storedListId: openedAt.millisecondsSinceEpoch,
          }),
        );
  }
}
