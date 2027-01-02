import '../../database/app_database.dart';
import '../protocol/sync_response.dart';
import 'sync_command_kind.dart';

abstract interface class SyncDataType {
  String get name;

  /// The kind of shared scope whose root record this type is, `null` for
  /// every other type. A root record has the id of its scope.
  String? get rootScopeKind;

  /// Throws [SyncLimitExceededException] for values the server never accepts.
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields);

  /// Inserts or replaces the record with the complete state from the server.
  /// Ignores fields and values this version does not know and throws a
  /// [FormatException] for a record it cannot read.
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  });

  /// [time] is the time of the command in Unix milliseconds, for fields the
  /// server fills with it.
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  });

  /// Changes only the record with [recordId] in [scopeId]. [time] is the time
  /// of the command in Unix milliseconds, for fields the server fills with it.
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  });

  /// Deletes only the record with [recordId] in [scopeId].
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  });

  /// Deletes the records of [scopeId] except [keptRecordIds]. A full state
  /// keeps the records it contains, so local data that refers to them stays.
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  });

  Future<void> deleteAllRecords(AppDatabase database);

  /// The label of the scope in notices, such as the name of a list.
  Future<String?> scopeLabel(AppDatabase database, String scopeId);
}

/// A data type that can take over a rejected command instead of leaving a
/// notice about it.
abstract interface class SyncRejectionHandler {
  /// Runs in the transaction that applies the response, while the command is
  /// still queued. [fields] are the fields of the command without those a later
  /// queued command of the record sets. Returns whether the data type took the
  /// rejection over, no notice is stored then.
  Future<bool> takeOverRejection(
    AppDatabase database, {
    required Map<String, Object?> fields,
    required SyncRejectionReason reason,
  });
}

class SyncLimitExceededException implements Exception {
  const SyncLimitExceededException({
    required this.dataType,
    required this.field,
  });

  final String dataType;
  final String field;

  @override
  String toString() =>
      'SyncLimitExceededException: $field of $dataType exceeds its limit';
}
