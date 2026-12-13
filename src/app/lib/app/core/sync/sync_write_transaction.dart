import 'data_types/sync_data_type.dart';

/// Changes local data and queues the matching commands. Every call checks the
/// limits of the data type first and throws [SyncLimitExceededException]
/// before anything changes and returns the id of the queued command.
abstract interface class SyncWriteTransaction {
  /// The id of the personal scope of the account. Throws
  /// `SyncNotReadyException` while the server has not sent that scope.
  String get personalScopeId;

  Future<String> create({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  });

  Future<String> setFields({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  });

  Future<String> delete({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
  });
}
