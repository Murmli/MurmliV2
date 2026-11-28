import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/models/market_category.dart';
import 'package:app/app/features/shopping_list/providers/shopping_list_repository.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';
import '../../../helpers/shopping_list.dart';

void main() {
  late AppDatabase database;

  Future<ProviderContainer> startApp() async {
    final container = createContainer(
      await createPreferences({}),
      database: database,
    );
    container.read(syncCoreProvider);
    await pumpEventQueue();
    return container;
  }

  Future<Map<String, int>> rowCountsByTable() async => {
    for (final table in database.allTables)
      table.actualTableName: (await database.select(table).get()).length,
  };

  Future<void> expectAllLocalDataWiped() async {
    final rowCounts = await rowCountsByTable()
      ..remove(database.syncStates.actualTableName);
    final state = await database.select(database.syncStates).getSingle();
    expect(rowCounts.values, everyElement(0));
    expect((state.accountId, state.deviceId, state.token), (null, null, null));
  }

  Future<void> storeListWithRecipeItem() => storeShoppingList(
    database,
    const TestShoppingList(
      items: [
        TestShoppingListItem(
          'Paprika',
          MarketCategory.vegetables,
          recipeShares: [(goulash, 3)],
        ),
      ],
    ),
  );

  Future<void> insertSyncRows() async {
    await database
        .into(database.syncCommands)
        .insert(
          SyncCommandsCompanion.insert(
            id: 'command',
            kind: 'upsert',
            scopeId: 'scope',
            dataType: 'shoppingListItem',
            recordId: 'record',
            time: 1,
          ),
        );
    await database
        .into(database.syncStates)
        .insertOnConflictUpdate(
          SyncStatesCompanion.insert(
            id: const Value(1),
            token: const Value('token'),
          ),
        );
    await database
        .into(database.syncScopes)
        .insert(
          SyncScopesCompanion.insert(scopeId: 'scope', kind: 'shoppingList'),
        );
    await database
        .into(database.shoppingCategoryOrders)
        .insert(
          ShoppingCategoryOrdersCompanion.insert(
            scopeId: 'personal',
            categories: [MarketCategory.frozen.key],
          ),
        );
    await database
        .into(database.accountSettings)
        .insert(
          AccountSettingsCompanion.insert(
            scopeId: 'personal',
            language: const Value('german'),
          ),
        );
    await database
        .into(database.accountSettingsReconciliations)
        .insert(const AccountSettingsReconciliationsCompanion(id: Value(1)));
    await database
        .into(database.syncMembers)
        .insert(
          SyncMembersCompanion.insert(
            scopeId: 'scope',
            memberId: 'member',
            name: 'Member',
            role: 'owner',
            state: 'active',
            isOwn: true,
          ),
        );
    await database
        .into(database.syncNotices)
        .insert(
          SyncNoticesCompanion.insert(
            kind: 'removedScope',
            scopeId: 'scope',
            createdAt: 1,
          ),
        );
  }

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  group('SyncCore wipe', () {
    test(
      'sign-out empties all tables and the next sign-in creates no list',
      () async {
        final container = await startApp();
        await signIn(container);
        await pumpEventQueue();
        await storeListWithRecipeItem();
        await insertSyncRows();

        await container.read(signedInAccountProvider.notifier).signOut();
        await pumpEventQueue();
        await expectAllLocalDataWiped();
        await signIn(container);
        await pumpEventQueue();

        expect(
          await container
              .read(shoppingListRepositoryProvider)
              .watchLists()
              .first,
          isEmpty,
        );
      },
    );

    test('start without sign-in empties all tables', () async {
      final previousSession = await startApp();
      await signIn(previousSession);
      await pumpEventQueue();
      await storeListWithRecipeItem();
      await insertSyncRows();
      previousSession.dispose();
      expect((await rowCountsByTable()).values, everyElement(isPositive));

      await startApp();

      await expectAllLocalDataWiped();
    });
  });
}
