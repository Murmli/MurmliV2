import 'dart:async';

import 'package:app/app/core/account_status/account_rights.dart';
import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/account_status/synced_account_status.dart';
import 'package:app/app/core/account_status/synced_account_status_provider.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/misc.dart';

import '../../../helpers/account_statuses.dart';
import '../sync/sync_test_setup.dart';

const _allRights = AccountRights(
  mayWrite: true,
  mayShare: true,
  mayTakeOverOwnership: true,
);
const _noRights = AccountRights(
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: false,
);

void main() {
  late SyncTestHarness harness;

  Future<void> start({List<Override> overrides = const []}) async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountStatusDataType()],
      overrides: overrides,
    );
    harness.container.listen(accountRightsProvider, (_, _) {});
  }

  Future<AccountRights> readRights() async {
    await pumpEventQueue();
    return harness.container.read(accountRightsProvider);
  }

  Future<void> receiveStatus(AccountStatus status) async {
    harness.server.answer(
      (_) => harness.response(
        token: 'status-token',
        scopes: [
          scopeBlock(personalScopeId, records: [accountStatusRecord(status)]),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
  }

  test('accountRights allow everything until a round brings the status, then '
      'follow every later round', () async {
    await start();
    expect(await readRights(), _allRights);

    await harness.completeFirstRound();
    expect(await readRights(), _allRights);

    await receiveStatus(readOnlyStatus);
    expect(await readRights(), _noRights);

    await receiveStatus(creditsStatus);
    expect(await readRights(), _allRights);
  });

  test('accountRights follow only the three rights, not the reason or the '
      'refund lock', () async {
    await start();
    await harness.completeFirstRound(
      records: [
        accountStatusRecord(creditsStatus.copyWith(refundLocked: true)),
      ],
    );
    expect(await readRights(), _allRights);

    await receiveStatus(readOnlyStatus.copyWith(reason: 'subscription'));
    expect(await readRights(), _noRights);

    await receiveStatus(onlyWritingStatus);
    expect(
      await readRights(),
      const AccountRights(
        mayWrite: true,
        mayShare: false,
        mayTakeOverOwnership: false,
      ),
    );

    await receiveStatus(unknownReasonStatus);
    expect(
      await readRights(),
      const AccountRights(
        mayWrite: false,
        mayShare: false,
        mayTakeOverOwnership: true,
      ),
    );
  });

  test('accountRights never show those of the previous account after a change '
      'of the account', () async {
    await start();
    await harness.completeFirstRound(
      records: [accountStatusRecord(readOnlyStatus)],
    );
    expect(await readRights(), _noRights);
    final rightsAtChange = <AccountRights>[];
    final laterRights = <AccountRights>[];
    harness.container
      ..listen(
        signedInAccountProvider,
        (_, _) =>
            rightsAtChange.add(harness.container.read(accountRightsProvider)),
      )
      ..listen(accountRightsProvider, (_, rights) => laterRights.add(rights));

    harness.container.read(signedInAccountProvider.notifier).state =
        const Account(id: 'other-account');

    expect(await readRights(), _allRights);
    expect(rightsAtChange, [_allRights]);
    expect(laterRights, everyElement(_allRights));
  });

  test(
    'accountRights allow everything once the status cannot be read',
    () async {
      final statuses = StreamController<SyncedAccountStatus?>();
      addTearDown(statuses.close);
      await start(
        overrides: [
          syncedAccountStatusProvider.overrideWith((ref) => statuses.stream),
        ],
      );
      statuses.add(
        const SyncedAccountStatus(status: readOnlyStatus, lastSyncedAt: null),
      );
      expect(await readRights(), _noRights);

      statuses.addError(StateError('unreadable'));

      expect(await readRights(), _allRights);
    },
  );
}
