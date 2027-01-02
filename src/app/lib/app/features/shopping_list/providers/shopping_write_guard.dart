import '../../../core/sync/sync_core.dart';
import '../data/shopping_list_exceptions.dart';
import '../models/writing/held_shopping_write.dart';
import '../models/writing/shopping_write_result.dart';

Future<ShoppingWriteResult> guardShoppingWrite(
  Future<void> Function() write,
) async {
  try {
    await write();
    return const ShoppingWriteResult.written();
  } on ShoppingListLimitExceededException catch (exception) {
    return ShoppingWriteResult.limitExceeded(exception.limit);
  } on SyncNotReadyException {
    return const ShoppingWriteResult.notReady();
  } on ShoppingListUnavailableException {
    return const ShoppingWriteResult.listUnavailable();
  } on ShoppingListNotOwnedException {
    return const ShoppingWriteResult.notOwned();
  } on AccountMayNotWriteException {
    return const ShoppingWriteResult.accountMayNotWrite();
  }
}

/// Like [guardShoppingWrite], with what the held write queued in its result.
Future<ShoppingWriteResult> guardHeldShoppingWrite(
  Future<HeldShoppingWrite> Function() write,
) async {
  HeldShoppingWrite? held;
  final result = await guardShoppingWrite(() async => held = await write());
  return result is ShoppingWritten ? ShoppingWriteResult.written(held) : result;
}
