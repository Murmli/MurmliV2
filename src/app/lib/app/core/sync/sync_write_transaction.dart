import 'data_types/sync_command_kind.dart';
import 'data_types/sync_data_type.dart';

/// A command that waits for a final result of the server.
typedef SyncQueuedCommand = ({
  SyncCommandKind kind,
  Map<String, Object?>? fields,
});

/// Changes local data and queues the matching commands. Every call checks the
/// limits of the data type first and throws [SyncLimitExceededException]
/// before anything changes and returns the id of the queued command.
abstract interface class SyncWriteTransaction {
  /// The id of the personal scope of the account. Throws
  /// `SyncNotReadyException` while the server has not sent that scope.
  String get personalScopeId;

  /// Whether the account may write, also `true` while its status is unknown.
  bool get mayWrite;

  bool get isAccountStatusKnown;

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

  /// With [exemptFromHold], the hold of the write does not apply to the
  /// record, and its earlier held commands are released with this one, which
  /// would otherwise wait behind them. None of them can be withdrawn.
  Future<String> delete({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    bool exemptFromHold = false,
  });

  /// The commands of the record still queued, in their order, also held ones
  /// and those a running request carries.
  Future<List<SyncQueuedCommand>> queuedCommandsOf({
    required SyncDataType dataType,
    required String recordId,
  });
}
