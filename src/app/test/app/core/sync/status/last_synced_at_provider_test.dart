import 'dart:io';

import 'package:app/app/core/account_profile/account_profile_data_type.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/core/sync/status/last_synced_at_provider.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sync_test_setup.dart';
import '../test_data_types.dart';

void main() {
  late SyncTestHarness harness;

  Future<void> startHarness({
    List<SyncDataType> dataTypes = testDataTypes,
    AppDatabase? database,
  }) async {
    harness = await SyncTestHarness.start(
      dataTypes: dataTypes,
      database: database,
    );
    harness.container.listen(lastSyncedAtProvider, (_, _) {});
  }

  Future<DateTime?> readLastSyncedAt() async {
    await pumpEventQueue();
    return harness.container.read(lastSyncedAtProvider).requireValue;
  }

  Future<void> runRoundWithResponse({required bool hasMore}) async {
    harness.now = harness.now.add(const Duration(minutes: 1));
    harness.server.answer(
      (_) => harness.response(token: 'next-token', hasMore: hasMore),
    );
    expect(
      await harness.core.runRound(),
      hasMore ? roundOutcomeRunningAgain : roundOutcome,
    );
  }

  test('lastSyncedAt is unknown until the last page of the first sync has '
      'arrived', () async {
    await startHarness();
    expect(await readLastSyncedAt(), isNull);

    await runRoundWithResponse(hasMore: true);
    expect(await readLastSyncedAt(), isNull);

    await runRoundWithResponse(hasMore: false);
    expect(await readLastSyncedAt(), harness.now.toLocal());
  });

  test('lastSyncedAt moves with every completed response, not with a page '
      'before the last or a failed round', () async {
    await startHarness();
    await harness.completeFirstRound();
    final firstSync = harness.now.toLocal();
    expect(await readLastSyncedAt(), firstSync);

    await runRoundWithResponse(hasMore: true);
    expect(await readLastSyncedAt(), firstSync);

    harness.server.answerProblem(500);
    expect(await harness.core.runRound(), const SyncRoundOutcome.failed());
    expect(await readLastSyncedAt(), firstSync);

    await runRoundWithResponse(hasMore: false);
    expect(await readLastSyncedAt(), harness.now.toLocal());
  });

  for (final (description, account) in [
    ('signing out', null),
    ('signing in with another account', const Account(id: 'other-account')),
  ]) {
    test('lastSyncedAt is unknown after $description', () async {
      await startHarness();
      await harness.completeFirstRound();
      expect(await readLastSyncedAt(), isNotNull);

      harness.container.read(signedInAccountProvider.notifier).state = account;

      expect(await readLastSyncedAt(), isNull);
      expect((await harness.readState()).lastSyncedAt, isNull);
    });
  }

  test('lastSyncedAt is known again after a restart of the app', () async {
    final directory = await Directory.systemTemp.createTemp('last_synced_at');
    addTearDown(() => directory.delete(recursive: true));
    AppDatabase openDatabase() =>
        AppDatabase(NativeDatabase(File('${directory.path}/app.sqlite')));
    const dataTypes = [AccountProfileDataType()];
    await startHarness(dataTypes: dataTypes, database: openDatabase());
    await harness.completeFirstRound();
    final lastSync = harness.now.toLocal();
    harness.container.dispose();
    await harness.database.close();

    await startHarness(dataTypes: dataTypes, database: openDatabase());

    expect(await readLastSyncedAt(), lastSync);
  });
}
