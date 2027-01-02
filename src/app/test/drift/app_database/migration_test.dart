// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:app/app/core/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v10.dart' as v10;
import 'generated/schema_v11.dart' as v11;
import 'generated/schema_v12.dart' as v12;
import 'generated/schema_v13.dart' as v13;
import 'generated/schema_v14.dart' as v14;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;
import 'generated/schema_v8.dart' as v8;
import 'generated/schema_v9.dart' as v9;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  test('migration from v1 to v2 keeps the shopping list and adds empty sync tables', () async {
    const oldList = v1.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v1.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'l',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
    );
    const oldRecipe = v1.ShoppingListItemRecipesData(
      itemId: 'item',
      recipeId: 'recipe',
      recipeTitle: 'Pancakes',
      quantity: 0.5,
    );
    const oldPosition = v1.ShoppingCategoryPositionsData(
      category: 'dairy',
      position: 3,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(oldDb.shoppingLists, oldList)
          ..insert(oldDb.shoppingListItems, oldItem)
          ..insert(oldDb.shoppingListItemRecipes, oldRecipe)
          ..insert(oldDb.shoppingCategoryPositions, oldPosition);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.shoppingLists).get(), [
          v2.ShoppingListsData.fromJson(oldList.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingListItems).get(), [
          v2.ShoppingListItemsData.fromJson(oldItem.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingListItemRecipes).get(), [
          v2.ShoppingListItemRecipesData.fromJson(oldRecipe.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingCategoryPositions).get(), [
          v2.ShoppingCategoryPositionsData.fromJson(oldPosition.toJson()),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), isEmpty);
        expect(await newDb.select(newDb.syncStates).get(), isEmpty);
        expect(await newDb.select(newDb.syncScopes).get(), isEmpty);
        expect(await newDb.select(newDb.syncMembers).get(), isEmpty);
        expect(await newDb.select(newDb.syncNotices).get(), isEmpty);
      },
    );
  });

  test(
    'migration from v2 to v3 keeps every row with an empty changedBy',
    () async {
      const oldList = v2.ShoppingListsData(id: 'list', name: 'Groceries');
      const oldItem = v2.ShoppingListItemsData(
        id: 'item',
        scopeId: 'list',
        name: 'Milk',
        quantity: 2,
        unit: 'liter',
        category: 'dairy',
        checked: 1,
        language: 'de',
        createdAt: 1,
        changedAt: 2,
      );
      const oldRecipe = v2.ShoppingListItemRecipesData(
        itemId: 'item',
        recipeId: 'recipe',
        recipeTitle: 'Pancakes',
        quantity: 0.5,
      );
      const oldPosition = v2.ShoppingCategoryPositionsData(
        category: 'dairy',
        position: 3,
      );
      const oldCommand = v2.SyncCommandsData(
        sequence: 1,
        id: 'command',
        kind: 'setFields',
        scopeId: 'list',
        dataType: 'shoppingListItem',
        recordId: 'item',
        fields: '{"checked":true}',
        time: 3,
        failedAttempts: 0,
      );

      await verifier.testWithDataIntegrity(
        oldVersion: 2,
        newVersion: 3,
        createOld: v2.DatabaseAtV2.new,
        createNew: v3.DatabaseAtV3.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch
            ..insert(oldDb.shoppingLists, oldList)
            ..insert(oldDb.shoppingListItems, oldItem)
            ..insert(oldDb.shoppingListItemRecipes, oldRecipe)
            ..insert(oldDb.shoppingCategoryPositions, oldPosition)
            ..insert(oldDb.syncCommands, oldCommand);
        },
        validateItems: (newDb) async {
          expect(await newDb.select(newDb.shoppingLists).get(), [
            v3.ShoppingListsData.fromJson(oldList.toJson()),
          ]);
          expect(await newDb.select(newDb.shoppingListItems).get(), [
            v3.ShoppingListItemsData.fromJson(oldItem.toJson()),
          ]);
          expect(await newDb.select(newDb.shoppingListItemRecipes).get(), [
            v3.ShoppingListItemRecipesData.fromJson(oldRecipe.toJson()),
          ]);
          expect(await newDb.select(newDb.shoppingCategoryPositions).get(), [
            v3.ShoppingCategoryPositionsData.fromJson(oldPosition.toJson()),
          ]);
          expect(await newDb.select(newDb.syncCommands).get(), [
            v3.SyncCommandsData.fromJson(oldCommand.toJson()),
          ]);
        },
      );
    },
  );

  test('migration from v3 to v4 drops the local category positions and keeps '
      'the queue', () async {
    const oldPosition = v3.ShoppingCategoryPositionsData(
      category: 'dairy',
      position: 3,
    );
    const oldCommand = v3.SyncCommandsData(
      sequence: 1,
      id: 'command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 3,
      failedAttempts: 0,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(oldDb.shoppingCategoryPositions, oldPosition)
          ..insert(oldDb.syncCommands, oldCommand);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.shoppingCategoryOrders).get(), isEmpty);
        expect(
          await newDb
              .customSelect(
                "SELECT name FROM sqlite_master "
                "WHERE name = 'shopping_category_positions'",
              )
              .get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.syncCommands).get(), [
          v4.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
      },
    );
  });

  test('migration from v4 to v5 adds empty account settings, keeps the queue '
      'and waits for a new first sync', () async {
    const oldState = v4.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );
    const oldCommand = v4.SyncCommandsData(
      sequence: 1,
      id: 'command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 3,
      failedAttempts: 0,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(oldDb.syncStates, oldState)
          ..insert(oldDb.syncCommands, oldCommand);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.accountSettings).get(), isEmpty);
        expect(
          await newDb.select(newDb.accountSettingsReconciliations).get(),
          isEmpty,
        );
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (state.accountId, state.deviceId, state.firstSyncCompleted),
          ('account', 'device', 0),
        );
        expect(await newDb.select(newDb.syncCommands).get(), [
          v5.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
      },
    );
  });

  test('migration from v5 to v6 drops the shopping list tables and keeps the '
      'queue, the account settings and the scopes', () async {
    const oldList = v5.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v5.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
    );
    const oldRecipe = v5.ShoppingListItemRecipesData(
      itemId: 'item',
      recipeId: 'recipe',
      recipeTitle: 'Pancakes',
      quantity: 0.5,
    );
    const oldCategoryOrder = v5.ShoppingCategoryOrdersData(
      scopeId: 'personal',
      categories: '["frozen"]',
    );
    const oldCommand = v5.SyncCommandsData(
      sequence: 1,
      id: 'command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 3,
      failedAttempts: 0,
    );
    const oldSettings = v5.AccountSettingsData(
      scopeId: 'personal',
      language: 'german',
      sendErrorReports: 0,
    );
    const oldListScope = v5.SyncScopesData(
      scopeId: 'list',
      kind: 'shoppingList',
    );
    const oldPersonalScope = v5.SyncScopesData(
      scopeId: 'personal',
      kind: 'personal',
    );
    const oldState = v5.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 6,
      createOld: v5.DatabaseAtV5.new,
      createNew: v6.DatabaseAtV6.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(oldDb.shoppingLists, oldList)
          ..insert(oldDb.shoppingListItems, oldItem)
          ..insert(oldDb.shoppingListItemRecipes, oldRecipe)
          ..insert(oldDb.shoppingCategoryOrders, oldCategoryOrder)
          ..insert(oldDb.syncCommands, oldCommand)
          ..insert(oldDb.accountSettings, oldSettings)
          ..insert(oldDb.syncScopes, oldListScope)
          ..insert(oldDb.syncScopes, oldPersonalScope)
          ..insert(oldDb.syncStates, oldState);
      },
      validateItems: (newDb) async {
        expect(
          await newDb
              .customSelect(
                'SELECT name FROM sqlite_master WHERE name IN '
                "('shopping_lists', 'shopping_list_items', "
                "'shopping_list_item_recipes', 'shopping_category_orders')",
              )
              .get(),
          isEmpty,
        );
        expect(
          await newDb.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.syncCommands).get(), [
          v6.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        expect(await newDb.select(newDb.accountSettings).get(), [
          v6.AccountSettingsData.fromJson(oldSettings.toJson()),
        ]);
        expect(
          await newDb.select(newDb.syncScopes).get(),
          unorderedEquals([
            v6.SyncScopesData.fromJson(oldListScope.toJson()),
            v6.SyncScopesData.fromJson(oldPersonalScope.toJson()),
          ]),
        );
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 1),
        );
      },
    );
  });

  test('migration from v6 to v7 adds empty shopping list tables, keeps the '
      'queue and resets the first sync', () async {
    const oldCommands = [
      v6.SyncCommandsData(
        sequence: 1,
        id: 'list-command',
        kind: 'create',
        scopeId: 'list',
        dataType: 'shoppingList',
        recordId: 'list',
        fields: '{"name":"Groceries"}',
        time: 3,
        failedAttempts: 0,
      ),
      v6.SyncCommandsData(
        sequence: 2,
        id: 'item-command',
        kind: 'setFields',
        scopeId: 'list',
        dataType: 'shoppingListItem',
        recordId: 'item',
        fields: '{"checked":true}',
        time: 4,
        failedAttempts: 0,
      ),
    ];
    const oldSettings = v6.AccountSettingsData(
      scopeId: 'personal',
      language: 'german',
      sendErrorReports: 0,
    );
    const oldListScope = v6.SyncScopesData(
      scopeId: 'list',
      kind: 'shoppingList',
    );
    const oldPersonalScope = v6.SyncScopesData(
      scopeId: 'personal',
      kind: 'personal',
    );
    const oldState = v6.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        for (final command in oldCommands) {
          batch.insert(oldDb.syncCommands, command);
        }
        batch
          ..insert(oldDb.accountSettings, oldSettings)
          ..insert(oldDb.syncScopes, oldListScope)
          ..insert(oldDb.syncScopes, oldPersonalScope)
          ..insert(oldDb.syncStates, oldState);
      },
      validateItems: (newDb) async {
        expect(
          [
            for (final row
                in await newDb
                    .customSelect(
                      'SELECT name FROM sqlite_master WHERE name IN '
                      "('shopping_lists', 'shopping_list_items', "
                      "'shopping_list_item_recipes', 'shopping_category_orders', "
                      "'shopping_list_items_scope_id')",
                    )
                    .get())
              row.read<String>('name'),
          ],
          unorderedEquals([
            'shopping_lists',
            'shopping_list_items',
            'shopping_list_item_recipes',
            'shopping_category_orders',
            'shopping_list_items_scope_id',
          ]),
        );
        expect(await newDb.select(newDb.shoppingLists).get(), isEmpty);
        expect(await newDb.select(newDb.shoppingListItems).get(), isEmpty);
        expect(
          await newDb.select(newDb.shoppingListItemRecipes).get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.shoppingCategoryOrders).get(), isEmpty);
        expect(
          await newDb.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.syncCommands).get(), [
          for (final command in oldCommands)
            v7.SyncCommandsData.fromJson(command.toJson()),
        ]);
        expect(await newDb.select(newDb.accountSettings).get(), [
          v7.AccountSettingsData.fromJson(oldSettings.toJson()),
        ]);
        expect(
          await newDb.select(newDb.syncScopes).get(),
          unorderedEquals([
            v7.SyncScopesData.fromJson(oldListScope.toJson()),
            v7.SyncScopesData.fromJson(oldPersonalScope.toJson()),
          ]),
        );
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 0),
        );
      },
    );
  });

  test('migration from v5 to v7 keeps the queue and starts the list tables '
      'empty', () async {
    const oldList = v5.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v5.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
    );
    const oldRecipe = v5.ShoppingListItemRecipesData(
      itemId: 'item',
      recipeId: 'recipe',
      recipeTitle: 'Pancakes',
      quantity: 0.5,
    );
    const oldCategoryOrder = v5.ShoppingCategoryOrdersData(
      scopeId: 'personal',
      categories: '["frozen"]',
    );
    const oldCommands = [
      v5.SyncCommandsData(
        sequence: 1,
        id: 'list-command',
        kind: 'create',
        scopeId: 'list',
        dataType: 'shoppingList',
        recordId: 'list',
        fields: '{"name":"Groceries"}',
        time: 3,
        failedAttempts: 0,
      ),
      v5.SyncCommandsData(
        sequence: 2,
        id: 'item-command',
        kind: 'setFields',
        scopeId: 'list',
        dataType: 'shoppingListItem',
        recordId: 'item',
        fields: '{"checked":true}',
        time: 4,
        failedAttempts: 0,
      ),
      v5.SyncCommandsData(
        sequence: 3,
        id: 'order-command',
        kind: 'setFields',
        scopeId: 'personal',
        dataType: 'shoppingCategoryOrder',
        recordId: 'personal',
        fields: '{"categories":["frozen"]}',
        time: 5,
        failedAttempts: 0,
      ),
    ];
    const oldSettings = v5.AccountSettingsData(
      scopeId: 'personal',
      language: 'german',
      sendErrorReports: 0,
    );
    const oldListScope = v5.SyncScopesData(
      scopeId: 'list',
      kind: 'shoppingList',
    );
    const oldPersonalScope = v5.SyncScopesData(
      scopeId: 'personal',
      kind: 'personal',
    );
    const oldState = v5.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 7,
      createOld: v5.DatabaseAtV5.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(oldDb.shoppingLists, oldList)
          ..insert(oldDb.shoppingListItems, oldItem)
          ..insert(oldDb.shoppingListItemRecipes, oldRecipe)
          ..insert(oldDb.shoppingCategoryOrders, oldCategoryOrder);
        for (final command in oldCommands) {
          batch.insert(oldDb.syncCommands, command);
        }
        batch
          ..insert(oldDb.accountSettings, oldSettings)
          ..insert(oldDb.syncScopes, oldListScope)
          ..insert(oldDb.syncScopes, oldPersonalScope)
          ..insert(oldDb.syncStates, oldState);
      },
      validateItems: (newDb) async {
        expect(
          [
            for (final row
                in await newDb
                    .customSelect(
                      'SELECT name FROM sqlite_master WHERE name IN '
                      "('shopping_lists', 'shopping_list_items', "
                      "'shopping_list_item_recipes', 'shopping_category_orders', "
                      "'shopping_list_items_scope_id')",
                    )
                    .get())
              row.read<String>('name'),
          ],
          unorderedEquals([
            'shopping_lists',
            'shopping_list_items',
            'shopping_list_item_recipes',
            'shopping_category_orders',
            'shopping_list_items_scope_id',
          ]),
        );
        expect(await newDb.select(newDb.shoppingLists).get(), isEmpty);
        expect(await newDb.select(newDb.shoppingListItems).get(), isEmpty);
        expect(
          await newDb.select(newDb.shoppingListItemRecipes).get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.shoppingCategoryOrders).get(), isEmpty);
        expect(
          await newDb.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(await newDb.select(newDb.syncCommands).get(), [
          for (final command in oldCommands)
            v7.SyncCommandsData.fromJson(command.toJson()),
        ]);
        expect(await newDb.select(newDb.accountSettings).get(), [
          v7.AccountSettingsData.fromJson(oldSettings.toJson()),
        ]);
        expect(
          await newDb.select(newDb.syncScopes).get(),
          unorderedEquals([
            v7.SyncScopesData.fromJson(oldListScope.toJson()),
            v7.SyncScopesData.fromJson(oldPersonalScope.toJson()),
          ]),
        );
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 0),
        );
      },
    );
  });

  test('migration from v7 to v8 adds an empty account profile, keeps lists, '
      'items and the queue and discards the token', () async {
    const oldList = v7.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v7.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
    );
    const oldCommand = v7.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v7.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 8,
      createOld: v7.DatabaseAtV7.new,
      createNew: v8.DatabaseAtV8.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.shoppingLists, oldList)
        ..insert(oldDb.shoppingListItems, oldItem)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.accountProfiles).get(), isEmpty);
        expect(await newDb.select(newDb.shoppingLists).get(), [
          v8.ShoppingListsData.fromJson(oldList.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingListItems).get(), [
          v8.ShoppingListItemsData.fromJson(oldItem.toJson()),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v8.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 1),
        );
      },
    );
  });

  test('migration from v8 to v9 keeps the members without an offer of the '
      'ownership and the queue and discards the token', () async {
    const oldMember = v8.SyncMembersData(
      scopeId: 'list',
      memberId: 'member',
      name: 'Anna',
      role: 'member',
      state: 'active',
      isOwn: 0,
    );
    const oldCommand = v8.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v8.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 8,
      newVersion: 9,
      createOld: v8.DatabaseAtV8.new,
      createNew: v9.DatabaseAtV9.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.syncMembers, oldMember)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.syncMembers).get(), [
          v9.SyncMembersData.fromJson({
            ...oldMember.toJson(),
            'ownershipOffered': 0,
          }),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v9.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 1),
        );
      },
    );
  });

  test('migration from v9 to v10 keeps the sync state with an unknown last '
      'sync, the queue and the scopes and discards the token', () async {
    const oldCommand = v9.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldScope = v9.SyncScopesData(scopeId: 'list', kind: 'shoppingList');
    const oldState = v9.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      lastCommandTime: 4,
      clockOffsetMilliseconds: 5,
      pollIntervalSeconds: 60,
      maxCommandsPerRequest: 500,
      maxRequestBytes: 1000000,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 9,
      newVersion: 10,
      createOld: v9.DatabaseAtV9.new,
      createNew: v10.DatabaseAtV10.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncScopes, oldScope)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.syncCommands).get(), [
          v10.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        expect(await newDb.select(newDb.syncScopes).get(), [
          v10.SyncScopesData.fromJson(oldScope.toJson()),
        ]);
        expect(await newDb.select(newDb.syncStates).get(), [
          const v10.SyncStatesData(
            id: 1,
            accountId: 'account',
            deviceId: 'device',
            lastCommandTime: 4,
            clockOffsetMilliseconds: 5,
            pollIntervalSeconds: 60,
            maxCommandsPerRequest: 500,
            maxRequestBytes: 1000000,
            localStateGeneration: 3,
            firstSyncCompleted: 1,
          ),
        ]);
      },
    );
  });

  test('migration from v10 to v11 keeps the items, not waiting for the AI, '
      'and the queue and discards the token', () async {
    const oldItem = v10.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
      changedBy: 'member',
    );
    const oldCommand = v10.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v10.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 10,
      newVersion: 11,
      createOld: v10.DatabaseAtV10.new,
      createNew: v11.DatabaseAtV11.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.shoppingListItems, oldItem)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.shoppingListItems).get(), [
          v11.ShoppingListItemsData.fromJson({
            ...oldItem.toJson(),
            'aiPending': 0,
          }),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v11.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 1),
        );
      },
    );
  });

  test('migration from v11 to v12 keeps the lists, the items and the queue, '
      'adds no credits and discards the token', () async {
    const oldList = v11.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v11.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
      changedBy: 'member',
      aiPending: 1,
    );
    const oldCommand = v11.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v11.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 11,
      newVersion: 12,
      createOld: v11.DatabaseAtV11.new,
      createNew: v12.DatabaseAtV12.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.shoppingLists, oldList)
        ..insert(oldDb.shoppingListItems, oldItem)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.shoppingLists).get(), [
          v12.ShoppingListsData.fromJson(oldList.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingListItems).get(), [
          v12.ShoppingListItemsData.fromJson(oldItem.toJson()),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v12.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        expect(await newDb.select(newDb.creditSnapshots).get(), isEmpty);
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
          ),
          ('account', 'device', null, 3, 1),
        );
      },
    );
  });

  test('migration from v12 to v13 keeps the lists, the items, the queue '
      'and the credits, adds no status and no purchase report and discards the '
      'token', () async {
    const oldList = v12.ShoppingListsData(id: 'list', name: 'Groceries');
    const oldItem = v12.ShoppingListItemsData(
      id: 'item',
      scopeId: 'list',
      name: 'Milk',
      quantity: 2,
      unit: 'liter',
      category: 'dairy',
      checked: 1,
      language: 'de',
      createdAt: 1,
      changedAt: 2,
      changedBy: 'member',
      aiPending: 1,
    );
    const oldCommand = v12.SyncCommandsData(
      sequence: 1,
      id: 'item-command',
      kind: 'setFields',
      scopeId: 'list',
      dataType: 'shoppingListItem',
      recordId: 'item',
      fields: '{"checked":true}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v12.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
      lastSyncedAt: 5,
    );
    const oldCredits = v12.CreditSnapshotsData(
      id: 1,
      response: '{"balance":5}',
      fetchedAt: 6,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 12,
      newVersion: 13,
      createOld: v12.DatabaseAtV12.new,
      createNew: v13.DatabaseAtV13.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.shoppingLists, oldList)
        ..insert(oldDb.shoppingListItems, oldItem)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState)
        ..insert(oldDb.creditSnapshots, oldCredits),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.shoppingLists).get(), [
          v13.ShoppingListsData.fromJson(oldList.toJson()),
        ]);
        expect(await newDb.select(newDb.shoppingListItems).get(), [
          v13.ShoppingListItemsData.fromJson(oldItem.toJson()),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v13.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        expect(await newDb.select(newDb.creditSnapshots).get(), [
          v13.CreditSnapshotsData.fromJson(oldCredits.toJson()),
        ]);
        expect(await newDb.select(newDb.accountStatuses).get(), isEmpty);
        expect(await newDb.select(newDb.purchaseReports).get(), isEmpty);
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
            state.lastSyncedAt,
          ),
          ('account', 'device', null, 3, 1, 5),
        );
      },
    );
  });

  test('migration from v13 to v14 keeps the account settings, the account '
      'status and the queue, adds no choice of the device and discards the '
      'token', () async {
    const oldSettings = v13.AccountSettingsData(
      scopeId: 'personal',
      language: 'german',
      sendErrorReports: 0,
    );
    const oldReconciliation = v13.AccountSettingsReconciliationsData(id: 1);
    const oldStatus = v13.AccountStatusesData(
      scopeId: 'personal',
      mayWrite: 0,
      mayShare: 0,
      mayTakeOverOwnership: 0,
      refundLocked: 0,
      reason: 'none',
    );
    const oldCommand = v13.SyncCommandsData(
      sequence: 1,
      id: 'settings-command',
      kind: 'setFields',
      scopeId: 'personal',
      dataType: 'accountSettings',
      recordId: 'personal',
      fields: '{"sendErrorReports":false}',
      time: 4,
      failedAttempts: 0,
    );
    const oldState = v13.SyncStatesData(
      id: 1,
      accountId: 'account',
      deviceId: 'device',
      token: 'token',
      clockOffsetMilliseconds: 0,
      localStateGeneration: 2,
      firstSyncCompleted: 1,
      lastSyncedAt: 5,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 13,
      newVersion: 14,
      createOld: v13.DatabaseAtV13.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch
        ..insert(oldDb.accountSettings, oldSettings)
        ..insert(oldDb.accountSettingsReconciliations, oldReconciliation)
        ..insert(oldDb.accountStatuses, oldStatus)
        ..insert(oldDb.syncCommands, oldCommand)
        ..insert(oldDb.syncStates, oldState),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.accountSettings).get(), [
          v14.AccountSettingsData.fromJson(oldSettings.toJson()),
        ]);
        expect(await newDb.select(newDb.accountSettingsReconciliations).get(), [
          v14.AccountSettingsReconciliationsData.fromJson(
            oldReconciliation.toJson(),
          ),
        ]);
        expect(await newDb.select(newDb.accountStatuses).get(), [
          v14.AccountStatusesData.fromJson(oldStatus.toJson()),
        ]);
        expect(await newDb.select(newDb.syncCommands).get(), [
          v14.SyncCommandsData.fromJson(oldCommand.toJson()),
        ]);
        expect(
          await newDb.select(newDb.accountSettingsOverrides).get(),
          isEmpty,
        );
        final state = await newDb.select(newDb.syncStates).getSingle();
        expect(
          (
            state.accountId,
            state.deviceId,
            state.token,
            state.localStateGeneration,
            state.firstSyncCompleted,
            state.lastSyncedAt,
          ),
          ('account', 'device', null, 3, 1, 5),
        );
      },
    );
  });
}
