import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../checks/failure_matcher.dart';
import '../simulated_device_setup.dart';
import 'device_incarnation.dart';
import 'device_snapshot.dart';
import 'simulated_device.dart';
import 'writing/rights_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RightsServer server;
  late SimulatedDevice device;

  setUpAll(prepareDevicePlatform);

  setUp(() async {
    final guard = installLoopbackGuard();
    server = RightsServer()
      ..putItem('milk')
      ..putItem('bread');
    device = await server.bootDeviceWith(guard);
  });

  Future<void> loseRight() async {
    server.mayWrite = false;
    await device.synchronize();
  }

  Future<List<SyncCommand>> queue() =>
      device.database.select(device.database.syncCommands).get();

  Future<Map<String, bool>> checkMarks() async => {
    for (final item
        in await device.database
            .select(device.database.shoppingListItems)
            .get())
      item.id: item.checked,
  };

  Future<void> deleteHeld(String itemId) =>
      device.undo.deleteItem(itemId, offer: deletionUndoDuration);

  test('a refused check is not offered to be taken back', () async {
    await loseRight();

    expect(await device.undo.checkHeld('milk'), isFalse);

    expect(device.undo.heldItemIds, isEmpty);
    expect(device.changes.refusedChangeCount, 1);
  });

  test('a held check is taken back without the right', () async {
    await device.undo.checkHeld('milk');
    await loseRight();
    expect(await queue(), hasLength(1));

    expect(await device.undo.takeBackCheck('milk'), isTrue);

    expect(await queue(), isEmpty);
    expect(await checkMarks(), {'milk': false, 'bread': false});
  });

  test('a check already sent is not taken back without the right', () async {
    await device.undo.checkHeld('milk');
    await device.sendToBackground();
    await loseRight();
    final before = await readLocalData(device.database);

    expect(await device.undo.takeBackCheck('milk'), isFalse);

    expect(await readLocalData(device.database), before);
    expect(device.undo.heldItemIds, isEmpty);
    expect(device.changes.refusedUndoCount, 1);
    expect(device.changes.refusedChangeCount, 0);
  });

  test('a held deletion is undone without the right', () async {
    await deleteHeld('milk');
    await loseRight();

    expect(await device.undo.undoDeletions(), isTrue);

    expect(await queue(), isEmpty);
    expect(await checkMarks(), {'milk': false, 'bread': false});
  });

  test('a deletion already sent is not undone without the right', () async {
    await deleteHeld('milk');
    await device.sendToBackground();
    await loseRight();

    expect(await device.undo.undoDeletions(), isFalse);

    expect(await queue(), isEmpty);
    expect((await checkMarks()).keys, ['bread']);
    expect(device.undo.deletions.itemsBefore, isEmpty);
    expect(device.changes.refusedUndoCount, 1);
  });

  test('a refused undo brings back what is still held', () async {
    await deleteHeld('milk');
    await device.sendToBackground();
    await deleteHeld('bread');
    await loseRight();

    expect(await device.undo.undoDeletions(), isFalse);

    expect(await queue(), isEmpty);
    expect((await checkMarks()).keys, ['bread']);
  });

  group('the app refuses without a reason', () {
    Future<void> injectRefusal() async {
      final incarnation = device.incarnation;
      final container = ProviderContainer(
        parent: incarnation.container,
        overrides: [
          shoppingItemActionsProvider.overrideWithValue(
            _RefusingAfterwards(
              incarnation.run(
                () => incarnation.container.read(shoppingItemActionsProvider),
              ),
            ),
          ),
        ],
      );
      device.incarnation = _FaultyIncarnation(incarnation, container);
      addTearDown(() {
        container.dispose();
        device.incarnation = incarnation;
      });
    }

    test('to undo a deletion although every item is back', () async {
      await deleteHeld('milk');
      await loseRight();
      await injectRefusal();

      await expectLater(
        device.undo.undoDeletions(),
        reports(['refused to undo the deletion although every item is back']),
      );
    });

    test('to take back a check although the item is unchecked', () async {
      await device.undo.checkHeld('milk');
      await loseRight();
      await injectRefusal();

      await expectLater(
        device.undo.takeBackCheck('milk'),
        reports(['refused to take back the check mark of item milk']),
      );
    });

    test('to undo a deletion although the account may write', () async {
      await deleteHeld('milk');
      await injectRefusal();

      await expectLater(
        device.undo.undoDeletions(),
        reports(['undoing the deletion ended with']),
      );
    });
  });
}

/// Takes back everything and still claims that the account may not write.
class _RefusingAfterwards implements ShoppingItemActions {
  _RefusingAfterwards(this._actions);

  final ShoppingItemActions _actions;

  @override
  Future<ShoppingWriteResult> restore(
    List<ShoppingItem> items, {
    HeldShoppingWrite? heldDeletion,
  }) async {
    await _actions.restore(items, heldDeletion: heldDeletion);
    return const ShoppingWriteResult.accountMayNotWrite();
  }

  @override
  Future<ShoppingWriteResult> uncheck(
    String itemId, {
    HeldShoppingWrite? heldCheck,
  }) async {
    await _actions.uncheck(itemId, heldCheck: heldCheck);
    return const ShoppingWriteResult.accountMayNotWrite();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FaultyIncarnation implements DeviceIncarnation {
  _FaultyIncarnation(this._incarnation, this.container);

  final DeviceIncarnation _incarnation;

  @override
  final ProviderContainer container;

  @override
  T run<T>(T Function() body) => _incarnation.run(body);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
