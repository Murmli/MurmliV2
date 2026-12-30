import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/features/credits/data/credit_snapshot_store.dart';
import 'package:app/app/features/credits/providers/credit_snapshot_store_provider.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';

// All amounts, prices and times are invented.
Map<String, Object?> _response({int balance = 4711}) => {
  'balance': balance,
  'origin': 'own',
  'lots': <Object?>[],
  'period': null,
  'prices': [
    {'actionKind': 'refineShoppingListItem', 'price': 1337},
  ],
};

void main() {
  late AppDatabase database;
  final fetchedAt = DateTime.utc(2026, 5, 6, 7, 8, 9);

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<ProviderContainer> startApp() async =>
      createContainer(await createPreferences({}), database: database);

  Future<CreditSnapshotStore> openStore() async =>
      (await startApp()).read(creditSnapshotStoreProvider);

  Future<void> bindTo(String? accountId) => database
      .into(database.syncStates)
      .insertOnConflictUpdate(
        SyncStatesCompanion.insert(
          id: const Value(1),
          accountId: Value(accountId),
        ),
      );

  Future<List<CreditSnapshotRow>> storedRows() =>
      database.select(database.creditSnapshots).get();

  test('a stored snapshot is back after a restart', () async {
    await bindTo('a');
    final store = await openStore();
    await store.write(
      accountId: 'a',
      response: _response(balance: 12),
      fetchedAt: DateTime.utc(2026),
    );
    await store.write(
      accountId: 'a',
      response: _response(),
      fetchedAt: fetchedAt,
    );

    final snapshot = await (await openStore()).read('a');

    expect(snapshot?.credits.balance, 4711);
    expect(snapshot?.credits.prices.single.price, 1337);
    expect(snapshot?.fetchedAt, fetchedAt);
  });

  for (final boundAccount in ['b', null]) {
    test('writing for an account stores nothing while the database is bound '
        'to ${boundAccount ?? 'none'}', () async {
      await bindTo(boundAccount);

      await (await openStore()).write(
        accountId: 'a',
        response: _response(),
        fetchedAt: fetchedAt,
      );

      expect(await storedRows(), isEmpty);
    });
  }

  test(
    'writing before the database knows any account stores nothing',
    () async {
      await (await openStore()).write(
        accountId: 'a',
        response: _response(),
        fetchedAt: fetchedAt,
      );

      expect(await storedRows(), isEmpty);
    },
  );

  test('the snapshot of the previous account is not read', () async {
    await bindTo('a');
    final store = await openStore();
    await store.write(
      accountId: 'a',
      response: _response(),
      fetchedAt: fetchedAt,
    );

    expect(await store.read('b'), isNull);
  });

  for (final (description, text) in [
    ('no JSON', '{"balance":4711'),
    ('no credits', '{"id":"account"}'),
  ]) {
    test('a stored text that is $description gives no snapshot and stays out '
        'of the log', () async {
      await bindTo('a');
      await database
          .into(database.creditSnapshots)
          .insert(
            CreditSnapshotsCompanion.insert(
              id: const Value(1),
              response: text,
              fetchedAt: 1,
            ),
          );
      final container = await startApp();

      expect(
        await container.read(creditSnapshotStoreProvider).read('a'),
        isNull,
      );
      expect(
        container.read(talkerProvider).history.map((entry) => '$entry').join(),
        isNot(contains('4711')),
      );
    });
  }

  test('a failing write does not throw and logs neither balance nor '
      'price', () async {
    await bindTo('a');
    await database.customStatement(
      'CREATE TRIGGER fail_write BEFORE INSERT ON credit_snapshots '
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    final container = await startApp();

    await container
        .read(creditSnapshotStoreProvider)
        .write(accountId: 'a', response: _response(), fetchedAt: fetchedAt);

    final entry = container.read(talkerProvider).history.single;
    final log = [
      entry.generateTextMessage(),
      entry.message,
      entry.exception,
      entry.error,
    ].join('\n');
    expect(log, contains('SqliteException'));
    expect(log, isNot(contains('4711')));
    expect(log, isNot(contains('1337')));
  });
}
