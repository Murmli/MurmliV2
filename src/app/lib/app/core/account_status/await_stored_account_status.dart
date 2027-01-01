import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../authentication/signed_in_account_provider.dart';
import '../database/app_database_provider.dart';
import 'account_status.dart';
import 'current_account_status_provider.dart';
import 'synced_account_status_provider.dart';

const _longestWait = Duration(seconds: 5);

/// Waits until [currentAccountStatusProvider] holds the stored status: right
/// after a round it can still hold the previous one. Returns after five seconds
/// at the latest, because the provider may never get there, for example after
/// an error while reading. Callers then decide with what it holds.
Future<void> awaitStoredAccountStatus(ProviderContainer container) async {
  var change = Completer<void>();
  final subscription = container.listen(currentAccountStatusProvider, (_, _) {
    if (!change.isCompleted) {
      change.complete();
    }
  });
  Future<void> follow() async {
    while (await _readStored(container) !=
        container.read(currentAccountStatusProvider)) {
      await change.future;
      change = Completer();
    }
  }

  try {
    await follow().timeout(_longestWait, onTimeout: () {});
  } finally {
    subscription.close();
  }
}

Future<AccountStatus?> _readStored(ProviderContainer container) async {
  final accountId = container.read(signedInAccountProvider)?.id;
  if (accountId == null) {
    return null;
  }
  final synced = await syncedAccountStatusOf(
    container.read(appDatabaseProvider),
    accountId,
  ).getSingleOrNull();
  return synced?.status;
}
