import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_mapping.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/failure_matcher.dart';
import '../../environment/loopback_guard.dart';
import '../../notes/note_data_type.dart';
import '../../random/action_effects.dart';
import '../../simulated_device_setup.dart';
import '../device_snapshot.dart';
import '../simulated_device.dart';
import 'rights_server.dart';

const _listId = RightsServer.listId;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late RightsServer server;
  late SimulatedDevice device;

  setUpAll(prepareDevicePlatform);

  setUp(() async {
    guard = installLoopbackGuard();
    server = RightsServer()
      ..putItem('milk')
      ..putSettings(language: 'german', sendErrorReports: true);
    device = await server.bootDeviceWith(guard);
    await device.notes.create('Note');
    await device.synchronize();
  });

  Future<void> loseRight() async {
    server.mayWrite = false;
    await device.synchronize();
  }

  Future<void> queueCommand() => device.database
      .into(device.database.syncCommands)
      .insert(
        SyncCommandsCompanion.insert(
          id: 'command',
          kind: 'delete',
          scopeId: _listId,
          dataType: 'shoppingListItem',
          recordId: 'milk',
          time: 1000,
        ),
      );

  group('without the right to write', () {
    setUp(loseRight);

    final changes = <String, Future<Object?> Function()>{
      'a new item': () => device.addItem(listId: _listId, text: 'Brot'),
      'an edited item': () async {
        final row = await device.database
            .select(device.database.shoppingListItems)
            .getSingle();
        return device.editItem(
          shoppingItemOf(row, null),
          const ShoppingItemEdit(
            name: 'Brot',
            quantity: null,
            unitKey: null,
            category: MarketCategory.dairy,
          ),
        );
      },
      'a check mark': () => device.setChecked('milk', checked: true),
      'a deleted item': () => device.deleteItems(['milk']),
      'a new list': () async =>
          await device.createListIfAllowed('Markt') != null,
      'a renamed list': () => device.renameList(_listId, 'Markt'),
      'a category order': () async {
        final order = await device.readCategoryOrder();
        return device.changeCategoryOrder(order.reversed.toList());
      },
      'a new note': () async => await device.notes.create('Other') != null,
      'a changed note': () async => device.notes.changeTitle(
        (await readNotes(device.database)).single,
        'Other',
      ),
      'a deleted note': () async =>
          device.notes.delete((await readNotes(device.database)).single),
    };
    for (final MapEntry(key: description, value: change) in changes.entries) {
      test('$description is refused without a trace', () async {
        final before = await readLocalData(device.database);

        expect(await change(), isFalse);

        expect(await readLocalData(device.database), before);
        expect(device.changes.refusedChangeCount, 1);
      });
    }

    for (final result in const [
      ShoppingWriteResult.accountMayNotWrite(),
      ShoppingWriteResult.written(),
    ]) {
      test('a change that ends with $result but queued a command is '
          'reported', () async {
        await expectLater(
          device.changes.run('adding', (_) async {
            await queueCommand();
            return result;
          }),
          reports(['adding without the right', 'sync_commands command']),
        );
      });

      test('a change that ends with $result but stored a value is '
          'reported', () async {
        await expectLater(
          device.changes.run('checking', (_) async {
            await device.database
                .update(device.database.shoppingListItems)
                .write(const ShoppingListItemsCompanion(checked: .new(true)));
            return result;
          }),
          reports(['checking without the right', 'shopping_list_items milk']),
        );
      });
    }

    test('a change that queues nothing succeeds', () async {
      expect(await device.resetCategoryOrder(), isTrue);
      expect(await device.renameList(_listId, 'Einkauf'), isTrue);
      expect(await device.deleteItems(['missing']), isTrue);
      expect(device.changes.refusedChangeCount, 0);
    });

    test('the own list is deleted with a command', () async {
      await device.deleteList(_listId);

      expect(device.ledger.openCommands.single.kind, 'delete');
      await device.synchronize();
      expect(device.ledger.openCommands, isEmpty);
    });

    test('a refusal to delete a list is reported', () async {
      await expectLater(
        device.changes.run(
          'deleting the list',
          (_) async => const ShoppingWriteResult.accountMayNotWrite(),
          needsRight: false,
        ),
        reports(['deleting the list ended with']),
      );
    });

    test('language and error reports apply only on the device', () async {
      final before = await readLocalData(device.database);
      final effects = ActionEffects(device.database, deviceName: device.name);

      expect(await device.setLanguage(AppLanguage.english), isFalse);
      expect(await device.setSendErrorReports(false), isFalse);

      await effects.expectLanguageOnDevice(AppLanguage.english);
      await effects.expectSendErrorReportsOnDevice(false);
      expect(await readLocalData(device.database), before);
      expect(device.changes.refusedChangeCount, 0);
    });
  });

  test('a refusal is reported while the account may write', () async {
    await expectLater(
      device.changes.run(
        'adding',
        (_) async => const ShoppingWriteResult.accountMayNotWrite(),
      ),
      reports(['adding ended with ShoppingAccountMayNotWrite']),
    );
  });

  test('a refusal is reported while the status is unknown', () async {
    await device.database.delete(device.database.accountStatuses).go();

    await expectLater(
      device.changes.run(
        'adding',
        (_) async => const ShoppingWriteResult.accountMayNotWrite(),
      ),
      reports(['adding ended with ShoppingAccountMayNotWrite']),
    );
  });

  test('a setting changed with the right goes to the account', () async {
    final effects = ActionEffects(device.database, deviceName: device.name);

    expect(await device.setLanguage(AppLanguage.english), isTrue);

    await effects.expectLanguage(AppLanguage.english);
    expect(await readSettingsOverrides(device.database), isEmpty);
  });

  test('the rights of the app follow every round', () async {
    bool mayWrite() => device.incarnation.run(
      () => device.incarnation.container.read(accountRightsProvider).mayWrite,
    );

    await loseRight();
    expect(mayWrite(), isFalse);

    server.mayWrite = true;
    await device.synchronize();
    expect(mayWrite(), isTrue);
  });
}
