import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../authentication/signed_in_account_provider.dart';
import '../database/app_database.dart';
import '../database/app_database_provider.dart';
import 'account_status.dart';
import 'synced_account_status.dart';

part 'synced_account_status_provider.g.dart';

/// `null` while the local data does not belong to the signed-in account.
@riverpod
Stream<SyncedAccountStatus?> syncedAccountStatus(Ref ref) {
  final accountId = ref.watch(signedInAccountProvider)?.id;
  return accountId == null
      ? Stream.value(null)
      : _syncedStatusOf(
          ref.watch(appDatabaseProvider),
          accountId,
        ).watchSingleOrNull();
}

/// The status stored right now, `null` while it is unknown. For callers that
/// react to another change of the same sync round, which can arrive before
/// [syncedAccountStatusProvider] has the new status.
Future<AccountStatus?> readStoredAccountStatus(
  ProviderContainer container,
) async {
  final accountId = container.read(signedInAccountProvider)?.id;
  if (accountId == null) {
    return null;
  }
  final stored = await _syncedStatusOf(
    container.read(appDatabaseProvider),
    accountId,
  ).getSingleOrNull();
  return stored?.status;
}

Selectable<SyncedAccountStatus> _syncedStatusOf(
  AppDatabase database,
  String accountId,
) {
  final states = database.syncStates;
  final statuses = database.accountStatuses;
  // After a change of the account, the data of the previous one stays until
  // the sync core has wiped it.
  final query = database.select(states).join([
    leftOuterJoin(statuses, const Constant(true)),
  ])..where(states.accountId.equals(accountId));
  return query.map((row) {
    final status = row.readTableOrNull(statuses);
    final lastSyncedAt = row.readTable(states).lastSyncedAt;
    return SyncedAccountStatus(
      status: status == null
          ? null
          : AccountStatus(
              mayWrite: status.mayWrite,
              mayShare: status.mayShare,
              mayTakeOverOwnership: status.mayTakeOverOwnership,
              refundLocked: status.refundLocked,
              reason: status.reason,
            ),
      lastSyncedAt: lastSyncedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastSyncedAt),
    );
  });
}
