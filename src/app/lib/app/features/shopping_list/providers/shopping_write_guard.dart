import '../../../core/sync/sync_core.dart';
import '../data/shopping_list_exceptions.dart';
import '../models/writing/shopping_write_result.dart';

// ShoppingListNotOwnedException propagates: only owned lists offer deletion.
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
  }
}
