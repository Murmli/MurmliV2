import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/screen/shopping_list_screen_state.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../dialogs/shopping_list_dialogs.dart';

/// Runs [action] after a sheet has closed, with what the list is by then, and
/// only while it is still the opened one.
AsyncCallback onCurrentList(
  WidgetRef ref,
  String listId,
  Future<void> Function(ShoppingListScreenOpened list) action,
) => () async {
  final current = ref.read(shoppingListScreenStateProvider);
  if (current is ShoppingListScreenOpened && current.listId == listId) {
    await action(current);
  }
};

/// Runs what [sheet] closed with, and does nothing once the opener is gone.
Future<void> runSheetFollowUp(
  BuildContext context,
  Future<AsyncCallback?> sheet,
) async {
  final followUp = await sheet;
  if (followUp != null && context.mounted) {
    await followUp();
  }
}

AsyncCallback deleteOwnCurrentList(
  BuildContext context,
  WidgetRef ref,
  String listId,
) => onCurrentList(ref, listId, (list) async {
  if (list.isOwned) {
    await confirmDeleteShoppingList(context, ref, list);
  }
});
