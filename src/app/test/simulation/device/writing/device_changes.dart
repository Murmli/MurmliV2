import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../device_snapshot.dart';
import '../simulated_device.dart';

typedef DeviceWrite = Future<ShoppingWriteResult?> Function(
  ProviderContainer container,
);

typedef _Outcome = ({ShoppingWriteResult? result, bool isRightMissing});

/// Runs what the user changes on a device. While the device knows that its
/// account may not write, the app has to refuse a change, and neither a refused
/// one nor one without any effect may leave a trace.
class DeviceChanges {
  DeviceChanges(this._device);

  final SimulatedDevice _device;
  var _refusedChangeCount = 0;
  var _refusedUndoCount = 0;

  int get refusedChangeCount => _refusedChangeCount;

  /// Counts checks and deletions the app refused to take back.
  int get refusedUndoCount => _refusedUndoCount;

  /// Returns false if the app refused the change because the account may not
  /// write, which a change that does not need the right never is.
  Future<bool> run(
    String description,
    DeviceWrite write, {
    bool needsRight = true,
  }) async {
    final (:result, :isRightMissing) = await _run(
      description,
      write,
      needsRight: needsRight,
    );
    if (result is ShoppingAccountMayNotWrite && isRightMissing) {
      _refusedChangeCount++;
      return false;
    }
    if (result is! ShoppingWritten) {
      _failWith(description, result);
    }
    return true;
  }

  /// Takes back [heldWrite], which works without the right as long as the app
  /// can withdraw its commands. Returns false if the app refused it because
  /// the account may not write. The caller has to check that the app had to.
  Future<bool> takeBack(
    String description,
    HeldShoppingWrite heldWrite,
    DeviceWrite write,
  ) async {
    final (:result, :isRightMissing) = await _run(
      description,
      write,
      takenBack: heldWrite,
    );
    if (result is ShoppingAccountMayNotWrite && isRightMissing) {
      _refusedUndoCount++;
      return false;
    }
    final isListGone =
        result is ShoppingListUnavailable &&
        await _isListMissing({
          for (final item in heldWrite.itemsBefore) item.listId,
        });
    if (result is! ShoppingWritten && !isListGone) {
      _failWith(description, result);
    }
    return true;
  }

  Never _failWith(String description, ShoppingWriteResult? result) =>
      fail('${_device.name}: $description ended with $result');

  Future<_Outcome> _run(
    String description,
    DeviceWrite write, {
    bool needsRight = true,
    HeldShoppingWrite takenBack = const HeldShoppingWrite(),
  }) async {
    final database = _device.database;
    final isRightMissing = needsRight && await readMayWrite(database) == false;
    final before = isRightMissing ? await readLocalData(database) : null;
    final result = await _device.perform(write);
    await _device.settleAfterWithdrawal(takenBack.commandIds);
    if (before != null) {
      await _device.expectUnchanged(
        since: before,
        cause: '$description without the right to write',
        takenBack: takenBack,
      );
    }
    return (result: result, isRightMissing: isRightMissing);
  }

  Future<bool> _isListMissing(Set<String> listIds) async {
    final database = _device.database;
    final localListIds = {
      for (final list in await database.select(database.shoppingLists).get())
        list.id,
    };
    return !localListIds.containsAll(listIds);
  }
}
