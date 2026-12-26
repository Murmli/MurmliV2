import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../authentication/signed_in_account_provider.dart';
import '../database/app_database_provider.dart';
import 'account_profile.dart';

part 'account_profile_provider.g.dart';

/// The profile of the signed-in account, `null` while the device does not know
/// it.
@riverpod
Stream<AccountProfile?> accountProfile(Ref ref) {
  final accountId = ref.watch(signedInAccountProvider)?.id;
  if (accountId == null) {
    return Stream.value(null);
  }
  final database = ref.watch(appDatabaseProvider);
  final profiles = database.accountProfiles;
  // After a change of the account, the data of the previous one stays until
  // the sync core has wiped it.
  final query = database.select(profiles).join([
    innerJoin(
      database.syncStates,
      database.syncStates.accountId.equals(accountId),
      useColumns: false,
    ),
  ]);
  return query.watchSingleOrNull().map(
    (row) => switch (row?.readTable(profiles)) {
      final profile? => AccountProfile(
        displayName: profile.displayName,
        displayNameConfirmed: profile.displayNameConfirmed,
      ),
      null => null,
    },
  );
}
