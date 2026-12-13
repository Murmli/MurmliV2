import 'data_types/sync_data_type.dart';

/// Puts back local records after `SyncCore.withdraw` took back the commands
/// that changed them, without queuing a command.
abstract interface class SyncLocalRestore {
  /// Writes the complete record like a record from the server, also one that
  /// a withdrawn delete removed. Does not restore a scope.
  Future<void> restoreRecord({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  });
}
