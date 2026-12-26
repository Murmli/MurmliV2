import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/account_profile/account_profile_data_type.dart';
import 'package:app/app/core/account_profile/account_profile_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../sync/sync_test_setup.dart';

void main() {
  late SyncTestHarness harness;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountProfileDataType()],
    );
    harness.container.listen(accountProfileProvider, (_, _) {});
  });

  Map<String, Object?> profileRecord(String name, {required bool confirmed}) =>
      {
        'dataType': 'accountProfile',
        'id': personalScopeId,
        'fields': {'displayName': name, 'displayNameConfirmed': confirmed},
      };

  Future<AccountProfile?> readProfile() async {
    await pumpEventQueue();
    return harness.container.read(accountProfileProvider).requireValue;
  }

  test('accountProfile is unknown until a round brings the profile, and a '
      'later round replaces it', () async {
    expect(await readProfile(), isNull);

    await harness.completeFirstRound(
      records: [profileRecord('Murmli 1', confirmed: false)],
    );
    expect(
      await readProfile(),
      const AccountProfile(
        displayName: 'Murmli 1',
        displayNameConfirmed: false,
      ),
    );

    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            personalScopeId,
            records: [profileRecord('Anna', confirmed: true)],
          ),
        ],
      ),
    );
    await harness.core.runRound();
    expect(
      await readProfile(),
      const AccountProfile(displayName: 'Anna', displayNameConfirmed: true),
    );
  });

  test('accountProfile is unknown after signing out', () async {
    await harness.completeFirstRound(
      records: [profileRecord('Anna', confirmed: true)],
    );
    expect(await readProfile(), isNotNull);

    await harness.container.read(signedInAccountProvider.notifier).signOut();

    expect(await readProfile(), isNull);
  });

  test('accountProfile hides the profile of another account that is not '
      'wiped yet', () async {
    await harness.completeFirstRound(
      records: [profileRecord('Anna', confirmed: true)],
    );

    await harness.database
        .update(harness.database.syncStates)
        .write(const SyncStatesCompanion(accountId: Value('other-account')));

    expect(await readProfile(), isNull);
  });
}
