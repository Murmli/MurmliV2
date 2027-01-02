import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report.dart';
import 'package:app/app/core/purchases/report/purchase_report_store.dart';
import 'package:app/app/core/purchases/report/purchase_report_store_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';

void main() {
  final report = PurchaseReport(
    customerInfoRequestedAt: DateTime.utc(2031, 4, 5, 6, 7, 8, 9),
    awaitsConfirmation: true,
    acceptedAt: DateTime.utc(2031, 4, 5, 6, 8),
    takesLonger: true,
  );
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<ProviderContainer> startAs(String accountId) async => createContainer(
    await createPreferences({}),
    database: database,
    signedInAccount: Account(id: accountId),
  );

  PurchaseReportStore storeOf(ProviderContainer container) =>
      container.read(purchaseReportStoreProvider);

  test('a stored report is back after a restart until it is '
      'deleted', () async {
    await storeOf(await startAs('a')).write('a', report);

    final store = storeOf(await startAs('a'));
    expect(await store.read('a'), report);

    await store.delete('a');
    expect(await store.read('a'), isNull);
  });

  test('another account neither reads, replaces nor deletes the '
      'report', () async {
    final store = storeOf(await startAs('a'));
    await store.write('a', report);

    expect(await store.read('b'), isNull);
    await store.write(
      'b',
      const PurchaseReport(
        customerInfoRequestedAt: null,
        awaitsConfirmation: false,
      ),
    );
    await store.delete('b');

    expect(await store.read('a'), report);
  });

  test('a write during a change of the account waits until the local data '
      'belongs to the new one', () async {
    final container = await startAs('a');
    final store = storeOf(container);
    final core = container.read(syncCoreProvider);

    unawaited(core.adoptAccount(null));
    unawaited(core.adoptAccount('b'));
    await store.write('b', report);

    expect(await store.read('b'), report);
  });

  test('a failing write does not throw and logs only the type of the '
      'error', () async {
    final container = await startAs('a');
    await database.customStatement(
      'CREATE TRIGGER fail_write BEFORE INSERT ON purchase_reports '
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );

    await storeOf(container).write('a', report);

    final entry = container.read(talkerProvider).history.single;
    final log =
        '${entry.generateTextMessage()} ${entry.exception} ${entry.error}';
    expect(log, contains('SqliteException'));
    expect(
      log,
      isNot(contains('${report.acceptedAt!.millisecondsSinceEpoch}')),
    );
  });
}
