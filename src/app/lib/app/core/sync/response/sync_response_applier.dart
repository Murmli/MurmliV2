import 'package:drift/drift.dart';
import 'package:talker/talker.dart';

import '../../database/app_database.dart';
import '../data_types/sync_command_kind.dart';
import '../data_types/sync_data_type.dart';
import '../protocol/sync_response.dart';
import '../protocol/sync_server_settings.dart';
import '../sync_command_holds.dart';
import '../sync_local_data.dart';
import '../sync_notice.dart';

const _attemptsBeforeParking = 5;
const _failingPeriodBeforeParking = Duration(hours: 1);
const _noticeLifetime = Duration(days: 30);

typedef SyncResponseApplication = ({
  bool runAgainImmediately,
  List<String> problems,
});

/// Applies a readable response. Runs inside one transaction, the problems
/// are reported by the caller after the commit.
class SyncResponseApplier {
  SyncResponseApplier({
    required this.local,
    required this.talker,
    required this.holds,
    required this.scopesRemovedByOwnAccount,
    required this.sendableCommandCount,
  });

  final SyncLocalData local;
  final Talker talker;
  final SyncCommandHolds holds;

  /// Kept in step with the removals and blocks of every response. It changes
  /// inside the transaction, so it is up to date before anyone sees a scope
  /// disappear.
  final Set<String> scopesRemovedByOwnAccount;

  /// The queued commands the next round may send, without held ones.
  final Future<int> Function() sendableCommandCount;

  AppDatabase get _database => local.database;

  Future<SyncResponseApplication> apply(
    SyncResponse response, {
    required SyncServerSettings settings,
    required List<SyncCommand> sentCommands,
    required SyncState sentState,
    required DateTime arrival,
  }) async {
    if (!await local.isUnchangedSince(sentState)) {
      return (runAgainImmediately: false, problems: const <String>[]);
    }
    final problems = <String>[];
    final rejectedScopeIds = await _removeScopesTheAccountMayNotCreate(
      response,
      sentCommands,
      arrival,
    );
    // Before the missing scopes: a notice takes its label from their rows.
    await _removeScopes(response, arrival, handledScopeIds: rejectedScopeIds);
    if (response.coversAllScopes) {
      await _removeScopesMissingFrom(response);
    }
    await _applyBlocks(response, problems);
    final (:removedCommand, :parkedCommand) = await _applyResults(
      response.results,
      sentCommands,
      arrival,
      problems,
    );
    await local.reapplyQueuedCommands();
    await local.updateState(
      SyncStatesCompanion(
        token: Value(parkedCommand ? null : response.token),
        clockOffsetMilliseconds: Value(
          response.serverTime - arrival.millisecondsSinceEpoch,
        ),
        pollIntervalSeconds: Value.absentIfNull(settings.pollIntervalSeconds),
        maxCommandsPerRequest: Value.absentIfNull(
          settings.maxCommandsPerRequest,
        ),
        maxRequestBytes: Value.absentIfNull(settings.maxRequestBytes),
        firstSyncCompleted: const Value(true),
        lastSyncedAt: response.hasMore
            ? const Value.absent()
            : Value(arrival.millisecondsSinceEpoch),
      ),
    );
    await (_database.delete(_database.syncNotices)..where(
          (notice) => notice.createdAt.isSmallerThanValue(
            arrival.subtract(_noticeLifetime).millisecondsSinceEpoch,
          ),
        ))
        .go();
    return (
      runAgainImmediately:
          response.hasMore ||
          (removedCommand && await sendableCommandCount() > 0),
      problems: problems,
    );
  }

  Future<void> _removeScopesMissingFrom(SyncResponse response) async {
    final responseScopeIds = {
      for (final block in response.scopes) block.scopeId,
    };
    for (final scope in await _database.select(_database.syncScopes).get()) {
      if (!responseScopeIds.contains(scope.scopeId)) {
        await local.removeScope(scope.scopeId);
      }
    }
  }

  /// Removes the scopes whose creation the server rejected because the account
  /// may not write and returns their ids. Has to run before the other
  /// removals, which drop the commands of a scope without their reason.
  Future<Set<String>> _removeScopesTheAccountMayNotCreate(
    SyncResponse response,
    List<SyncCommand> sentCommands,
    DateTime arrival,
  ) async {
    final removedScopeIds = {
      for (final removedScope in response.removedScopes) removedScope.scopeId,
    };
    final presentScopeIds = {
      for (final block in response.scopes) block.scopeId,
    };
    final rejectedScopeIds = <String>{};
    for (final (index, result) in response.results.indexed) {
      final command = sentCommands[index];
      final scopeId = command.scopeId;
      final isRemoved =
          removedScopeIds.contains(scopeId) ||
          (response.coversAllScopes && !presentScopeIds.contains(scopeId));
      if (!isRemoved ||
          !_createsScope(command) ||
          _decisionOf(result) !=
              (
                status: SyncResultStatus.rejected,
                reason: SyncRejectionReason.accountMayNotWrite,
              )) {
        continue;
      }
      final label = await _removeScopeWithCommands(scopeId);
      // Nobody else took the scope away, the notice explains its end.
      scopesRemovedByOwnAccount.add(scopeId);
      rejectedScopeIds.add(scopeId);
      await _addRejectionNotice(
        command,
        SyncRejectionReason.accountMayNotWrite,
        arrival,
        label: label,
      );
    }
    return rejectedScopeIds;
  }

  bool _createsScope(SyncCommand command) =>
      command.kind == SyncCommandKind.create.name &&
      local.dataTypeNamed(command.dataType)?.rootScopeKind != null;

  /// Returns the label the scope had.
  Future<String?> _removeScopeWithCommands(String scopeId) async {
    final scope = await (_database.select(
      _database.syncScopes,
    )..where((scope) => scope.scopeId.equals(scopeId))).getSingleOrNull();
    final label = switch (scope) {
      final scope? =>
        await local.rootDataTypeOf(scope.kind)?.scopeLabel(_database, scopeId),
      null => null,
    };
    await local.removeScope(scopeId);
    await (_database.delete(
      _database.syncCommands,
    )..where((command) => command.scopeId.equals(scopeId))).go();
    return label;
  }

  Future<void> _removeScopes(
    SyncResponse response,
    DateTime arrival, {
    required Set<String> handledScopeIds,
  }) async {
    for (final removedScope in response.removedScopes) {
      final scopeId = removedScope.scopeId;
      if (handledScopeIds.contains(scopeId)) {
        continue;
      }
      final label = await _removeScopeWithCommands(scopeId);
      if (removedScope.removedByOwnAccount) {
        scopesRemovedByOwnAccount.add(scopeId);
      } else {
        scopesRemovedByOwnAccount.remove(scopeId);
        await local.addNotice(
          SyncNoticeKind.removedScope,
          scopeId: scopeId,
          createdAt: arrival,
          label: label,
        );
      }
    }
  }

  Future<void> _applyBlocks(
    SyncResponse response,
    List<String> problems,
  ) async {
    for (final block in response.scopes) {
      final scopeId = block.scopeId;
      scopesRemovedByOwnAccount.remove(scopeId);
      await _database
          .into(_database.syncScopes)
          .insertOnConflictUpdate(
            SyncScopesCompanion.insert(scopeId: scopeId, kind: block.kind),
          );
      final writtenRecordIds = <SyncDataType, Set<String>>{};
      for (final record in block.records) {
        final dataType = local.dataTypeNamed(record.dataType);
        if (dataType == null) {
          continue;
        }
        if (record.fields case final Map<String, Object?> fields
            when await _writeServerRecord(
              dataType,
              scopeId: scopeId,
              recordId: record.id,
              fields: fields,
            )) {
          writtenRecordIds.putIfAbsent(dataType, () => {}).add(record.id);
          holds.rememberServerChange(record.id, (fields: fields));
          continue;
        }
        talker.warning(
          'Skipped the sync record ${record.id} of ${record.dataType}',
        );
        problems.add('Skipped a sync record of ${record.dataType}');
      }
      if (block.fullState) {
        holds.rememberFullState(scopeId, {
          for (final record in block.records) record.id,
        });
        for (final dataType in local.dataTypes) {
          await dataType.deleteScopeRecords(
            _database,
            scopeId,
            keptRecordIds: writtenRecordIds[dataType] ?? const {},
          );
        }
      }
      for (final deletedRecord in block.deletedRecords) {
        await local
            .dataTypeNamed(deletedRecord.dataType)
            ?.deleteRecord(
              _database,
              scopeId: scopeId,
              recordId: deletedRecord.id,
            );
        holds.rememberServerChange(deletedRecord.id, (fields: null));
      }
      await (_database.delete(
        _database.syncMembers,
      )..where((member) => member.scopeId.equals(scopeId))).go();
      for (final member in block.members) {
        await _database
            .into(_database.syncMembers)
            .insert(
              SyncMembersCompanion.insert(
                scopeId: scopeId,
                memberId: member.memberId,
                name: member.name,
                role: member.role,
                state: member.state.name,
                isOwn: member.isOwn,
                ownershipOffered: Value(member.ownershipOffered),
              ),
            );
      }
    }
  }

  /// Returns `false` for a record the data type failed to write, whose
  /// partial changes are rolled back by the savepoint of the nested
  /// transaction.
  Future<bool> _writeServerRecord(
    SyncDataType dataType, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) async {
    try {
      await _database.transaction(
        () => dataType.writeServerRecord(
          _database,
          scopeId: scopeId,
          recordId: recordId,
          fields: fields,
        ),
      );
      return true;
    } on Exception {
      return false;
    }
  }

  Future<({bool removedCommand, bool parkedCommand})> _applyResults(
    List<SyncCommandResult> results,
    List<SyncCommand> sentCommands,
    DateTime arrival,
    List<String> problems,
  ) async {
    var removedCommand = false;
    var parkedCommand = false;
    for (final (index, result) in results.indexed) {
      final command = sentCommands[index];
      final (:status, :reason) = _decisionOf(result);
      switch (status) {
        case SyncResultStatus.applied || SyncResultStatus.ignored:
          removedCommand |= await local.deleteCommand(command.id);
        case SyncResultStatus.rejected:
          if (await local.commandWithId(command.id) == null) {
            continue;
          }
          final rejectionReason = reason ?? SyncRejectionReason.invalid;
          final takenOver = await _takeOverRejection(command, rejectionReason);
          await local.deleteCommand(command.id);
          removedCommand = true;
          if (!takenOver) {
            await _addRejectionNotice(command, rejectionReason, arrival);
          }
        case SyncResultStatus.failed:
          if (await _parkAfterRepeatedFailure(command.id, arrival)) {
            parkedCommand = true;
            problems.add(parkedCommandProblem(command, 'failed repeatedly'));
          }
        case SyncResultStatus.accepted || SyncResultStatus.alreadyProcessed:
          break;
      }
    }
    return (removedCommand: removedCommand, parkedCommand: parkedCommand);
  }

  Future<void> _addRejectionNotice(
    SyncCommand command,
    SyncRejectionReason reason,
    DateTime arrival, {
    String? label,
  }) => local.addNotice(
    SyncNoticeKind.rejectedCommand,
    scopeId: command.scopeId,
    createdAt: arrival,
    dataType: command.dataType,
    recordId: command.recordId,
    commandKind: command.kind,
    reason: reason.name,
    label: label,
  );

  Future<bool> _takeOverRejection(
    SyncCommand command,
    SyncRejectionReason reason,
  ) async => switch (local.dataTypeNamed(command.dataType)) {
    final SyncRejectionHandler handler => handler.takeOverRejection(
      _database,
      fields: await local.fieldsNotSetLater(command),
      reason: reason,
    ),
    _ => false,
  };

  Future<bool> _parkAfterRepeatedFailure(
    String commandId,
    DateTime arrival,
  ) async {
    final command = await local.commandWithId(commandId);
    if (command == null) {
      return false;
    }
    final failedAttempts = command.failedAttempts + 1;
    final firstFailedAt =
        command.firstFailedAt ?? arrival.millisecondsSinceEpoch;
    if (failedAttempts >= _attemptsBeforeParking &&
        arrival.millisecondsSinceEpoch - firstFailedAt >=
            _failingPeriodBeforeParking.inMilliseconds) {
      return local.park(command, at: arrival);
    }
    await (_database.update(
      _database.syncCommands,
    )..where((row) => row.id.equals(commandId))).write(
      SyncCommandsCompanion(
        failedAttempts: Value(failedAttempts),
        firstFailedAt: Value(firstFailedAt),
      ),
    );
    return false;
  }
}

({SyncResultStatus status, SyncRejectionReason? reason}) _decisionOf(
  SyncCommandResult result,
) => switch (result) {
  SyncCommandResult(
    status: SyncResultStatus.alreadyProcessed,
    original: SyncOriginalResult(:final status, :final reason),
  ) ||
  SyncCommandResult(
    :final status,
    :final reason,
  ) => (status: status, reason: reason),
};
