import 'package:dart_mappable/dart_mappable.dart';

import 'account_status.dart';

part 'synced_account_status.mapper.dart';

/// The stored status and the time of the last complete sync, read together.
@MappableClass()
class SyncedAccountStatus with SyncedAccountStatusMappable {
  const SyncedAccountStatus({required this.status, required this.lastSyncedAt});

  /// `null` until a round has brought it, which after an update can be later
  /// than [lastSyncedAt].
  final AccountStatus? status;

  /// When the last page of an answer arrived, by the clock of the device.
  final DateTime? lastSyncedAt;
}
