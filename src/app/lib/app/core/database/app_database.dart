import 'package:drift/drift.dart';

import 'app_database.steps.dart';
import 'tables/account_profile_tables.dart';
import 'tables/account_settings_tables.dart';
import 'tables/account_status_tables.dart';
import 'tables/credit_tables.dart';
import 'tables/purchase_tables.dart';
import 'tables/shopping_list_tables.dart';
import 'tables/sync_tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    SyncCommands,
    SyncStates,
    SyncScopes,
    SyncMembers,
    SyncNotices,
    AccountProfiles,
    AccountSettings,
    AccountSettingsReconciliations,
    AccountSettingsOverrides,
    ShoppingLists,
    ShoppingListItems,
    ShoppingListItemRecipes,
    ShoppingCategoryOrders,
    CreditSnapshots,
    AccountStatuses,
    PurchaseReports,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 14;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from > to) {
        await _recreateAllTables(migrator);
        return;
      }
      await _runMigrationSteps(migrator, from, to);
      await _discardSyncToken();
    },
    beforeOpen: (details) => customStatement('PRAGMA foreign_keys = ON'),
  );

  Future<void> _runMigrationSteps(Migrator migrator, int from, int to) async {
    await customStatement('PRAGMA foreign_keys = OFF');
    await migrator.runMigrationSteps(
      from: from,
      to: to,
      steps: migrationSteps(
        from1To2: (migrator, schema) => transaction(() async {
          await migrator.createTable(schema.syncCommands);
          await migrator.createTable(schema.syncStates);
          await migrator.createTable(schema.syncScopes);
          await migrator.createTable(schema.syncMembers);
          await migrator.createTable(schema.syncNotices);
        }),
        from2To3: (migrator, schema) => transaction(
          () => migrator.addColumn(
            schema.shoppingListItems,
            schema.shoppingListItems.changedBy,
          ),
        ),
        from3To4: (migrator, schema) => transaction(() async {
          await migrator.deleteTable('shopping_category_positions');
          await migrator.createTable(schema.shoppingCategoryOrders);
        }),
        // The merge of the device settings into the account waits for the
        // first full state with the new data type, or its create could
        // overwrite values other devices already wrote.
        from4To5: (migrator, schema) => transaction(() async {
          await migrator.createTable(schema.accountSettings);
          await migrator.createTable(schema.accountSettingsReconciliations);
          await customStatement(
            'UPDATE sync_states SET first_sync_completed = 0',
          );
        }),
        // Local list data is dropped on purpose; from6To7 recreates the
        // tables and the sync token discarded after the steps brings the
        // full state back.
        from5To6: (migrator, _) => transaction(() async {
          await migrator.deleteTable('shopping_list_item_recipes');
          await migrator.deleteTable('shopping_list_items');
          await migrator.deleteTable('shopping_lists');
          await migrator.deleteTable('shopping_category_orders');
        }),
        // Writes wait for the first full state, which carries the list data
        // types this version registers.
        from6To7: (migrator, schema) => transaction(() async {
          await migrator.createTable(schema.shoppingLists);
          await migrator.createTable(schema.shoppingListItems);
          await migrator.createIndex(schema.shoppingListItemsScopeId);
          await migrator.createTable(schema.shoppingListItemRecipes);
          await migrator.createTable(schema.shoppingCategoryOrders);
          await customStatement(
            'UPDATE sync_states SET first_sync_completed = 0',
          );
        }),
        from7To8: (migrator, schema) =>
            transaction(() => migrator.createTable(schema.accountProfiles)),
        from8To9: (migrator, schema) => transaction(
          () => migrator.addColumn(
            schema.syncMembers,
            schema.syncMembers.ownershipOffered,
          ),
        ),
        from9To10: (migrator, schema) => transaction(
          () => migrator.addColumn(
            schema.syncStates,
            schema.syncStates.lastSyncedAt,
          ),
        ),
        from10To11: (migrator, schema) => transaction(
          () => migrator.addColumn(
            schema.shoppingListItems,
            schema.shoppingListItems.aiPending,
          ),
        ),
        from11To12: (migrator, schema) =>
            transaction(() => migrator.createTable(schema.creditSnapshots)),
        from12To13: (migrator, schema) => transaction(() async {
          await migrator.createTable(schema.accountStatuses);
          await migrator.createTable(schema.purchaseReports);
        }),
        from13To14: (migrator, schema) => transaction(
          () => migrator.createTable(schema.accountSettingsOverrides),
        ),
      ),
    );
    final foreignKeyViolations = await customSelect('PRAGMA foreign_key_check')
        .get();
    if (foreignKeyViolations.isNotEmpty) {
      throw StateError(
        'The migration from $from to $to broke '
        '${foreignKeyViolations.length} foreign keys',
      );
    }
    await customStatement('PRAGMA foreign_keys = ON');
  }

  // A downgrade only happens when switching to an older build. Tables of the
  // newer version are unknown here and must go too, or a later upgrade could
  // not create them again; the synced data comes back from the server.
  Future<void> _recreateAllTables(Migrator migrator) => transaction(() async {
    final tables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%'",
    ).get();
    for (final table in tables) {
      await migrator.deleteTable(table.read<String>('name'));
    }
    await migrator.createAll();
  });

  // The new version may know data types or fields the old token never
  // fetched, so the next round fetches the full state once.
  Future<void> _discardSyncToken() => update(syncStates).write(
    SyncStatesCompanion.custom(
      token: const Constant<String>(null),
      localStateGeneration: syncStates.localStateGeneration + const Constant(1),
    ),
  );
}
