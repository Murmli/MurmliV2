import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'account_status.dart';
import 'synced_account_status_provider.dart';

part 'current_account_status_provider.g.dart';

/// `null` while the status is unknown.
@Riverpod(keepAlive: true)
AccountStatus? currentAccountStatus(Ref ref) =>
    // While loading for another account or after an error, the state still holds
    // the previous status.
    switch (ref.watch(syncedAccountStatusProvider)) {
      AsyncData(isLoading: false, :final value) => value?.status,
      _ => null,
    };
