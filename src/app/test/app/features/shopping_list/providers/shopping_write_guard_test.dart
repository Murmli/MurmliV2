import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_exceptions.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/shopping_write_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a completed write returns written', () async {
    expect(
      await guardShoppingWrite(() async {}),
      const ShoppingWriteResult.written(),
    );
  });

  test('a write before the first sync returns notReady', () async {
    expect(
      await guardShoppingWrite(() async => throw const SyncNotReadyException()),
      const ShoppingWriteResult.notReady(),
    );
  });

  test('a write on a vanished list returns listUnavailable', () async {
    expect(
      await guardShoppingWrite(
        () async => throw const ShoppingListUnavailableException(),
      ),
      const ShoppingWriteResult.listUnavailable(),
    );
  });

  test('a write over a limit returns limitExceeded with that limit', () async {
    expect(
      await guardShoppingWrite(
        () async => throw const ShoppingListLimitExceededException(
          ShoppingListLimit.itemsPerList,
        ),
      ),
      const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
    );
  });

  test('a deletion of a list of someone else returns notOwned', () async {
    expect(
      await guardShoppingWrite(
        () async => throw const ShoppingListNotOwnedException(),
      ),
      const ShoppingWriteResult.notOwned(),
    );
  });

  test(
    'a write the account status forbids returns accountMayNotWrite',
    () async {
      expect(
        await guardShoppingWrite(
          () async => throw const AccountMayNotWriteException(),
        ),
        const ShoppingWriteResult.accountMayNotWrite(),
      );
    },
  );
}
