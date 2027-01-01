import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'account_rights.dart';
import 'synced_account_status_provider.dart';

part 'account_rights_provider.g.dart';

/// Allows everything while the status is unknown, the server decides then.
@Riverpod(keepAlive: true)
AccountRights accountRights(Ref ref) {
  // While loading for another account or after an error, the state still holds
  // the previous status.
  final status = switch (ref.watch(syncedAccountStatusProvider)) {
    AsyncData(isLoading: false, :final value) => value?.status,
    _ => null,
  };
  return AccountRights(
    mayWrite: status?.mayWrite ?? true,
    mayShare: status?.mayShare ?? true,
    mayTakeOverOwnership: status?.mayTakeOverOwnership ?? true,
  );
}
