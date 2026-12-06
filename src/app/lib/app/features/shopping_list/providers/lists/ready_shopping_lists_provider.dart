import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/sync/sync_core.dart';
import '../../models/lists/shopping_list_summary.dart';
import 'shopping_lists_provider.dart';

part 'ready_shopping_lists_provider.g.dart';

@riverpod
List<ShoppingListSummary>? readyShoppingLists(Ref ref) {
  final signedInAccountId = ref.watch(
    signedInAccountProvider.select((account) => account?.id),
  );
  if (signedInAccountId == null ||
      !(ref.watch(firstSyncCompletedProvider).value ?? false)) {
    return null;
  }
  return ref.watch(shoppingListsProvider).value;
}
