import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../authentication/signed_in_account_provider.dart';
import '../database/app_database.dart';
import '../database/app_database_provider.dart';
import 'account_profile.dart';

part 'account_profile_provider.g.dart';

typedef StoredAccountProfileReader = Future<AccountProfile?> Function();

@riverpod
Stream<AccountProfile?> accountProfile(Ref ref) {
  final accountId = ref.watch(signedInAccountProvider)?.id;
  return accountId == null
      ? Stream.value(null)
      : _profileOf(
          ref.watch(appDatabaseProvider),
          accountId,
        ).watchSingleOrNull();
}

/// Reads what a finished sync round has stored: [accountProfile] delivers it
/// only some time after the round.
@riverpod
StoredAccountProfileReader storedAccountProfileReader(Ref ref) {
  final accountId = ref.watch(signedInAccountProvider)?.id;
  final database = ref.watch(appDatabaseProvider);
  return () async => accountId == null
      ? null
      : await _profileOf(database, accountId).getSingleOrNull();
}

Selectable<AccountProfile> _profileOf(AppDatabase database, String accountId) {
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
  return query.map((row) {
    final profile = row.readTable(profiles);
    return AccountProfile(
      displayName: profile.displayName,
      displayNameConfirmed: profile.displayNameConfirmed,
    );
  });
}
