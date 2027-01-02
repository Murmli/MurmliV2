import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/account_status/synced_account_status.dart';
import 'package:app/app/core/account_status/synced_account_status_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../helpers/account_statuses.dart';
import '../sync/sync_test_setup.dart';

void main() {
  late SyncTestHarness harness;
  late List<SyncedAccountStatus?> delivered;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountStatusDataType()],
    );
    delivered = [];
    harness.container.listen(syncedAccountStatusProvider, (_, synced) {
      if (synced case AsyncData(:final value)) {
        delivered.add(value);
      }
    });
  });

  Future<SyncedAccountStatus?> readSynced() async {
    await pumpEventQueue();
    return harness.container.read(syncedAccountStatusProvider).requireValue;
  }

  void answerLaterRound(List<Object?> records, {bool hasMore = false}) =>
      harness.server.answer(
        (_) => harness.response(
          token: 'later-token',
          scopes: [scopeBlock(personalScopeId, records: records)],
          hasMore: hasMore,
        ),
      );

  test('syncedAccountStatus is unknown until a round brings the status, and a '
      'later round replaces it together with its time', () async {
    expect(
      await readSynced(),
      const SyncedAccountStatus(status: null, lastSyncedAt: null),
    );

    final firstTime = harness.now;
    await harness.completeFirstRound(
      records: [accountStatusRecord(subscriptionStatus)],
    );
    final first = SyncedAccountStatus(
      status: subscriptionStatus,
      lastSyncedAt: firstTime.toLocal(),
    );
    expect(await readSynced(), first);

    final laterTime = harness.now = firstTime.add(const Duration(minutes: 1));
    answerLaterRound([accountStatusRecord(unknownReasonStatus)]);
    expect(await harness.core.runRound(), roundOutcome);
    final later = SyncedAccountStatus(
      status: unknownReasonStatus,
      lastSyncedAt: laterTime.toLocal(),
    );
    expect(await readSynced(), later);

    expect(delivered.skip(1), [first, later]);
  });

  test('syncedAccountStatus keeps the time of the last complete round while '
      'an answer has more pages', () async {
    final firstTime = harness.now;
    await harness.completeFirstRound(
      records: [accountStatusRecord(subscriptionStatus)],
    );
    harness.now = firstTime.add(const Duration(minutes: 1));
    answerLaterRound([accountStatusRecord(unknownReasonStatus)], hasMore: true);

    expect(await harness.core.runRound(), roundOutcomeRunningAgain);

    expect(
      await readSynced(),
      SyncedAccountStatus(
        status: unknownReasonStatus,
        lastSyncedAt: firstTime.toLocal(),
      ),
    );
  });

  test('syncedAccountStatus is unknown after signing out', () async {
    await harness.completeFirstRound(
      records: [accountStatusRecord(subscriptionStatus)],
    );
    expect(await readSynced(), isNotNull);

    await harness.container.read(signedInAccountProvider.notifier).signOut();

    expect(await readSynced(), isNull);
  });

  test('syncedAccountStatus hides the status of another account that is not '
      'wiped yet', () async {
    await harness.completeFirstRound(
      records: [accountStatusRecord(subscriptionStatus)],
    );

    await harness.database
        .update(harness.database.syncStates)
        .write(const SyncStatesCompanion(accountId: Value('other-account')));

    expect(await readSynced(), isNull);
  });
}
