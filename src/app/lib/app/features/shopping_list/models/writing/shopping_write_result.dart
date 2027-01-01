import 'package:dart_mappable/dart_mappable.dart';

import 'held_shopping_write.dart';
import 'shopping_list_limit.dart';

part 'shopping_write_result.mapper.dart';

@MappableClass()
sealed class ShoppingWriteResult with ShoppingWriteResultMappable {
  const ShoppingWriteResult();

  const factory ShoppingWriteResult.written([HeldShoppingWrite? held]) =
      ShoppingWritten;

  const factory ShoppingWriteResult.limitExceeded(ShoppingListLimit limit) =
      ShoppingLimitExceeded;

  const factory ShoppingWriteResult.notReady() = ShoppingNotReady;

  const factory ShoppingWriteResult.listUnavailable() = ShoppingListUnavailable;

  const factory ShoppingWriteResult.notOwned() = ShoppingListNotOwned;

  const factory ShoppingWriteResult.accountMayNotWrite() =
      ShoppingAccountMayNotWrite;
}

@MappableClass()
final class ShoppingWritten extends ShoppingWriteResult
    with ShoppingWrittenMappable {
  const ShoppingWritten([this.held]);

  /// What a held write queued, `null` for a write without hold.
  final HeldShoppingWrite? held;
}

@MappableClass()
final class ShoppingLimitExceeded extends ShoppingWriteResult
    with ShoppingLimitExceededMappable {
  const ShoppingLimitExceeded(this.limit);

  final ShoppingListLimit limit;
}

@MappableClass()
final class ShoppingNotReady extends ShoppingWriteResult
    with ShoppingNotReadyMappable {
  const ShoppingNotReady();
}

@MappableClass()
final class ShoppingListUnavailable extends ShoppingWriteResult
    with ShoppingListUnavailableMappable {
  const ShoppingListUnavailable();
}

@MappableClass()
final class ShoppingListNotOwned extends ShoppingWriteResult
    with ShoppingListNotOwnedMappable {
  const ShoppingListNotOwned();
}

@MappableClass()
final class ShoppingAccountMayNotWrite extends ShoppingWriteResult
    with ShoppingAccountMayNotWriteMappable {
  const ShoppingAccountMayNotWrite();
}
