import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../drift/app_database/generated/schema.dart';
import '../../../../helpers/authentication.dart';
import '../../../core/sync/sync_test_setup.dart';

const _listScopeId = 'list';
const _commandId = 'queued-command';

void main() {
  late SchemaVerifier verifier;

  setUp(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  for (final version in [5, 6]) {
    test('after an update from version $version the first round fetches the '
        'full state and keeps the queued command', () async {
      final schema = await verifier.schemaAt(version);
      schema.rawDatabase
        ..execute(
          'INSERT INTO sync_states '
          '(id, account_id, device_id, token, first_sync_completed) '
          "VALUES (1, '$accountId', 'device', 'old-token', 1)",
        )
        ..execute(
          'INSERT INTO sync_scopes (scope_id, kind) '
          "VALUES ('$personalScopeId', 'personal'), "
          "('$_listScopeId', 'shoppingList')",
        )
        ..execute(
          'INSERT INTO sync_commands '
          '(id, kind, scope_id, data_type, record_id, fields, time) '
          "VALUES ('$_commandId', 'setFields', '$_listScopeId', "
          "'shoppingListItem', 'milk', '{\"checked\":true}', 1)",
        );
      final harness = await SyncTestHarness.start(
        dataTypes: const [
          AccountSettingsDataType(),
          ShoppingListDataType(),
          ShoppingListItemDataType(),
          ShoppingCategoryOrderDataType(),
        ],
        database: AppDatabase(schema.newConnection()),
      );
      final createdAt = harness.now.millisecondsSinceEpoch;
      harness.server.answer(
        (_) => harness.response(
          token: 'new-token',
          coversAllScopes: true,
          scopes: [
            scopeBlock(
              personalScopeId,
              fullState: true,
              records: [
                {
                  'dataType': 'shoppingCategoryOrder',
                  'id': personalScopeId,
                  'fields': {
                    'categories': ['frozen'],
                  },
                },
              ],
            ),
            scopeBlock(
              _listScopeId,
              kind: 'shoppingList',
              fullState: true,
              records: [
                {
                  'dataType': 'shoppingList',
                  'id': _listScopeId,
                  'fields': {'name': 'Groceries'},
                },
                {
                  'dataType': 'shoppingListItem',
                  'id': 'milk',
                  'fields': {
                    'name': 'Milk',
                    'category': 'dairy',
                    'language': 'de',
                    'checked': false,
                    'createdAt': createdAt,
                    'changedAt': createdAt,
                  },
                },
              ],
            ),
          ],
        ),
      );

      expect(await harness.core.runRound(), roundOutcome);

      final firstRequest = harness.server.requestBodies.first;
      expect(firstRequest['token'], isNull);
      expect(
        firstRequest['dataTypes'],
        containsAll([
          'accountSettings',
          'shoppingList',
          'shoppingListItem',
          'shoppingCategoryOrder',
        ]),
      );
      final database = harness.database;
      final lists = await database.select(database.shoppingLists).get();
      expect(
        [for (final list in lists) (list.id, list.name)],
        [(_listScopeId, 'Groceries')],
      );
      final items = await database.select(database.shoppingListItems).get();
      expect(
        [for (final item in items) (item.id, item.checked)],
        [('milk', true)],
      );
      final orders = await database
          .select(database.shoppingCategoryOrders)
          .get();
      expect(orders.single.scopeId, personalScopeId);
      expect(orders.single.categories, ['frozen']);
      expect(
        [for (final command in await harness.readCommands()) command.id],
        [_commandId],
      );
    });
  }
}
