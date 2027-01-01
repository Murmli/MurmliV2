import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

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
    expect(
      (state.accountId, state.deviceId, state.token, state.lastSyncedAt),
      (null, null, null, null),
    );
  }

  Future<void> insertSyncRows() async {
    await database
        .into(database.syncCommands)
        .insert(
          SyncCommandsCompanion.insert(
            id: 'command',
            kind: 'upsert',
            scopeId: 'scope',
            dataType: 'accountSettings',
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
            lastSyncedAt: const Value(1),
          ),
        );
    await database
        .into(database.syncScopes)
        .insert(SyncScopesCompanion.insert(scopeId: 'scope', kind: 'personal'));
    await database
        .into(database.accountProfiles)
        .insert(
          AccountProfilesCompanion.insert(
            scopeId: 'personal',
            displayName: 'Anna',
            displayNameConfirmed: true,
          ),
        );
    await database
        .into(database.accountStatuses)
        .insert(
          AccountStatusesCompanion.insert(
            scopeId: 'personal',
            mayWrite: true,
            mayShare: true,
            mayTakeOverOwnership: true,
            refundLocked: false,
            reason: 'subscription',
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
        .into(database.accountSettingsOverrides)
        .insert(
          const AccountSettingsOverridesCompanion(
            id: Value(1),
            sendErrorReports: Value(false),
          ),
        );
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
    await database
        .into(database.shoppingLists)
        .insert(ShoppingListsCompanion.insert(id: 'scope', name: 'Groceries'));
    await database
        .into(database.shoppingListItems)
        .insert(
          ShoppingListItemsCompanion.insert(
            id: 'item',
            scopeId: 'scope',
            name: 'Milk',
            category: 'dairy',
            language: 'de',
            createdAt: 1,
            changedAt: 1,
          ),
        );
    await database
        .into(database.shoppingListItemRecipes)
        .insert(
          ShoppingListItemRecipesCompanion.insert(
            itemId: 'item',
            recipeId: 'recipe',
            recipeName: 'Pancakes',
          ),
        );
    await database
        .into(database.shoppingCategoryOrders)
        .insert(
          ShoppingCategoryOrdersCompanion.insert(
            scopeId: 'personal',
            categories: const ['frozen'],
          ),
        );
    await database
        .into(database.creditSnapshots)
        .insert(
          CreditSnapshotsCompanion.insert(
            id: const Value(1),
            response: '{"balance":5}',
            fetchedAt: 1,
          ),
        );
    await database
        .into(database.purchaseReports)
        .insert(
          PurchaseReportsCompanion.insert(
            id: const Value(1),
            customerInfoRequestedAt: const Value(1),
            acceptedAt: const Value(2),
            awaitsConfirmation: true,
            takesLonger: false,
          ),
        );
  }

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  group('SyncCore wipe', () {
    test('sign-out empties all tables and the next sign-in creates no list '
        'locally', () async {
      final container = await startApp();
      await signIn(container);
      await pumpEventQueue();
      await insertSyncRows();

      await container.read(signedInAccountProvider.notifier).signOut();
      await pumpEventQueue();
      await expectAllLocalDataWiped();

      await signIn(container);
      await pumpEventQueue();
      expect(await database.select(database.shoppingLists).get(), isEmpty);
    });

    test('start without sign-in empties all tables', () async {
      final previousSession = await startApp();
      await signIn(previousSession);
      await pumpEventQueue();
      await insertSyncRows();
      previousSession.dispose();
      expect((await rowCountsByTable()).values, everyElement(isPositive));

      await startApp();

      await expectAllLocalDataWiped();
    });
  });
}
