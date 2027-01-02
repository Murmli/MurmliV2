import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'account_rights.dart';
import 'current_account_status_provider.dart';

part 'account_rights_provider.g.dart';

/// Allows everything while the status is unknown, the server decides then.
@Riverpod(keepAlive: true)
AccountRights accountRights(Ref ref) {
  final status = ref.watch(currentAccountStatusProvider);
  return AccountRights(
    mayWrite: status?.mayWrite ?? true,
    mayShare: status?.mayShare ?? true,
    mayTakeOverOwnership: status?.mayTakeOverOwnership ?? true,
  );
}
