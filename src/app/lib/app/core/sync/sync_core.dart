import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:talker/talker.dart';

import '../api/api_client_provider.dart';
import '../api/api_trace_interceptor.dart';
import '../api/problems/api_failure_reader.dart';
import '../api/requests/api_request_timeout.dart';
import '../authentication/signed_in_account_provider.dart';
import '../concurrency/serial_queue.dart';
import '../crash_reporting/crash_reporter.dart';
import '../crash_reporting/crash_reporter_provider.dart';
import '../database/app_database.dart';
import '../database/app_database_provider.dart';
import '../identifiers/new_uuid.dart';
import '../logging/talker_provider.dart';
import '../time/clock_provider.dart';
import 'data_types/sync_command_kind.dart';
import 'data_types/sync_data_type.dart';
import 'data_types/sync_data_types_provider.dart';
import 'protocol/sync_request.dart';
import 'protocol/sync_request_options.dart';
import 'protocol/sync_response.dart';
import 'protocol/sync_server_settings.dart';
import 'response/sync_response_applier.dart';
import 'response/sync_response_reader.dart';
import 'status/read_again_after_hold.dart';
import 'sync_command_holds.dart';
import 'sync_local_data.dart';
import 'sync_local_restore.dart';
import 'sync_notice.dart';
import 'sync_round_outcome.dart';
import 'sync_write_transaction.dart';

part 'sync_core.g.dart';

const _builtInMaxRequestBytes = 1000000;
const _builtInMaxCommandsPerRequest = 500;
const _builtInLiveHeartbeat = Duration(seconds: 25);
const _builtInLiveReconnectWindow = Duration(seconds: 5);
const _clockJumpTolerance = Duration(minutes: 5);
const _applyFailuresBeforeDiscardingToken = 3;
const personalScopeKind = 'personal';

@Riverpod(keepAlive: true)
SyncCore syncCore(Ref ref) {
  final core = SyncCore(
    database: ref.watch(appDatabaseProvider),
    apiClient: ref.watch(apiClientProvider),
    clock: ref.watch(appClockProvider),
    dataTypes: ref.watch(syncDataTypesProvider),
    crashReporter: ref.watch(crashReporterProvider),
    talker: ref.watch(talkerProvider),
    signOutOfGoneAccount: () =>
        ref.read(signedInAccountProvider.notifier).signOutOfGoneAccount(),
  );
  ref
    ..onDispose(core.dispose)
    ..listen(
      signedInAccountProvider,
      (previous, next) => unawaited(core.adoptAccount(next?.id)),
      fireImmediately: true,
    );
  return core;
}

@riverpod
Stream<bool> firstSyncCompleted(Ref ref) =>
    ref.watch(syncCoreProvider).watchFirstSyncCompleted();

@riverpod
Stream<List<SyncNotice>> syncNotices(Ref ref) =>
    ref.watch(syncCoreProvider).watchNotices();

class SyncNotReadyException implements Exception {
  const SyncNotReadyException();

  @override
  String toString() =>
      'SyncNotReadyException: no account or no completed first sync yet';
}

class AccountMayNotWriteException implements Exception {
  const AccountMayNotWriteException();

  @override
  String toString() =>
      'AccountMayNotWriteException: the account status forbids the change';
}

typedef _RequestInputs = ({
  SyncState state,
  List<SyncCommand> commands,
  int queueLength,
  int? oldestCommandTime,
});

/// The sequences of the first and the last command of a scope that wait for a
/// final result of the server.
typedef SyncWaitingCommands = ({int firstSequence, int lastSequence});

typedef _PlannedRequest = ({
  SyncState state,
  List<SyncCommand> sentCommands,
  SyncRequest body,
});

class SyncCore {
  SyncCore({
    required AppDatabase database,
    required this._apiClient,
    required this._clock,
    required List<SyncDataType> dataTypes,
    required this._crashReporter,
    required this._talker,
    required this._signOutOfGoneAccount,
  }) : _database = database,
       _local = SyncLocalData(database: database, dataTypes: dataTypes),
       _holds = SyncCommandHolds(_clock);

  final AppDatabase _database;
  final Dio _apiClient;
  final Clock _clock;
  final CrashReporter _crashReporter;
  final Talker _talker;
  final Future<bool> Function() _signOutOfGoneAccount;
  final SyncLocalData _local;
  final SyncCommandHolds _holds;
  final _scopesRemovedByOwnAccount = <String>{};
  late final _applier = SyncResponseApplier(
    local: _local,
    talker: _talker,
    holds: _holds,
    scopesRemovedByOwnAccount: _scopesRemovedByOwnAccount,
    sendableCommandCount: _sendableCommandCount,
  );
  final _commandsQueued = StreamController<Duration?>.broadcast();

  final _accountOperations = SerialQueue();
  String? _expectedAccountId;
  Object? _accountSession;
  Future<SyncRoundOutcome>? _runningRound;
  Future<SyncRoundOutcome>? _followUpRound;
  int? _commandLimitAfterTooLarge;
  var _consecutiveApplyFailures = 0;
  CancelToken? _requestCancelToken;
  var _liveHeartbeat = _builtInLiveHeartbeat;
  var _liveReconnectWindow = _builtInLiveReconnectWindow;

  /// Emits the hold of every write that queued commands, `null` for a write
  /// without hold or with commands exempt from it, and the hold of every
  /// [extendHold] that moved the end.
  Stream<Duration?> get commandsQueued => _commandsQueued.stream;

  /// Identifies the stay of the signed-in account on this device, `null` while
  /// signed out. Signing in again starts a new one, also with the same account.
  Object? get accountSession => _accountSession;

  /// Runs [action] in one transaction: either all its changes and commands
  /// are stored or none. [action] must not await work outside the database,
  /// which would block all database access meanwhile. Throws
  /// [SyncNotReadyException] before the first completed sync of the
  /// signed-in account and [AccountMayNotWriteException] once [action] queues
  /// a command the account status forbids.
  ///
  /// With [hold], rounds leave the queued commands out until [hold] has
  /// passed, so [withdraw] can take them back before the server sees them.
  /// Every held write moves the end of all held commands, which are released
  /// together. Commands exempt from the hold are sent as if the write had none,
  /// but the write still moves the end of the commands held before.
  Future<T> write<T>(
    Future<T> Function(SyncWriteTransaction transaction) action, {
    Duration? hold,
  }) async {
    final (result, queued, heldFor) = await _database.transaction(() async {
      final state = await _local.readState();
      if (!_isReady(state)) {
        throw const SyncNotReadyException();
      }
      final personalScope =
          await (_database.select(_database.syncScopes)
                ..where((scope) => scope.kind.equals(personalScopeKind))
                ..limit(1))
              .getSingleOrNull();
      final accountStatus = await (_database.select(
        _database.accountStatuses,
      )..limit(1)).getSingleOrNull();
      final transaction = _SyncWriteTransaction(
        local: _local,
        clock: _clock,
        state: state,
        personalScopeId: personalScope?.scopeId,
        mayWrite: accountStatus?.mayWrite ?? true,
        isAccountStatusKnown: accountStatus != null,
      );
      final result = await action(transaction);
      if (transaction.lastCommandTime != state.lastCommandTime) {
        await _local.updateState(
          SyncStatesCompanion(
            lastCommandTime: Value(transaction.lastCommandTime),
          ),
        );
      }
      final queuedCommands = transaction.queuedCommands;
      final exemptRecordIds = transaction.recordIdsExemptFromHold;
      _holds.forgetRecords(exemptRecordIds);
      final commandsToHold = {
        for (final MapEntry(key: commandId, value: record)
            in queuedCommands.entries)
          if (!exemptRecordIds.contains(record.recordId)) commandId: record,
      };
      // Held before the commit, so no round reads the commands unheld.
      if (hold != null && queuedCommands.isNotEmpty) {
        if (commandsToHold.isEmpty) {
          _holds.extend(hold);
        } else {
          _holds.hold(commandsToHold, hold);
        }
      }
      return (
        result,
        queuedCommands.isNotEmpty,
        exemptRecordIds.isEmpty ? hold : null,
      );
    });
    if (queued && !_commandsQueued.isClosed) {
      _commandsQueued.add(heldFor);
    }
    return result;
  }

  /// Takes back [commandIds], queued by writes with a hold, and runs
  /// [restoreLocal] to put back the local values they changed, all in one
  /// transaction. Succeeds only while every command is still queued, no
  /// request has carried any of them, no later command targets one of their
  /// records and the server has not changed or deleted one of these records
  /// during the hold; otherwise returns `false` and changes nothing. Only a
  /// delete can be taken back after a change of the server, whose fields then
  /// win over the restored ones.
  Future<bool> withdraw(
    List<String> commandIds,
    Future<void> Function(SyncLocalRestore restore) restoreLocal,
  ) async {
    if (commandIds.isEmpty) {
      return true;
    }
    final withdrawn = await _database.transaction(() async {
      if (!_holds.canWithdraw(commandIds)) {
        return false;
      }
      final commands = await (_database.select(
        _database.syncCommands,
      )..where((command) => command.id.isIn(commandIds))).get();
      if (commands.length != commandIds.toSet().length) {
        return false;
      }
      if (await _hasLaterCommand(commands)) {
        return false;
      }
      final serverFieldsByRecord = <String, Map<String, Object?>>{};
      for (final command in commands) {
        if (_holds.serverChangeOf(command.recordId) case (:final fields)) {
          if (fields == null || command.kind != SyncCommandKind.delete.name) {
            return false;
          }
          serverFieldsByRecord[command.recordId] = fields;
        }
      }
      await (_database.delete(
        _database.syncCommands,
      )..where((command) => command.id.isIn(commandIds))).go();
      await restoreLocal(_SyncLocalRestore(_local, serverFieldsByRecord));
      if (serverFieldsByRecord.isNotEmpty) {
        // The fields of the server lack earlier own commands still queued.
        await _local.reapplyQueuedCommands();
      }
      return true;
    });
    if (withdrawn) {
      _holds.forget(commandIds);
    }
    return withdrawn;
  }

  /// Whether a command outside [commands] targets one of their records and was
  /// queued after one of them.
  Future<bool> _hasLaterCommand(List<SyncCommand> commands) async {
    final firstSequenceByRecord = _firstSequenceByRecord(commands);
    final otherCommands =
        await (_database.select(_database.syncCommands)..where(
              (other) =>
                  other.recordId.isIn(firstSequenceByRecord.keys) &
                  other.id.isNotIn([
                    for (final command in commands) command.id,
                  ]),
            ))
            .get();
    return otherCommands.any(
      (other) => other.sequence > firstSequenceByRecord[other.recordId]!,
    );
  }

  /// Keeps every held command back for at least [hold] from now, as a held
  /// write would, without writing. Does nothing when no command is held.
  void extendHold(Duration hold) {
    if (_holds.extend(hold) && !_commandsQueued.isClosed) {
      _commandsQueued.add(hold);
    }
  }

  /// The time until held commands may be sent, `null` when none waits.
  Duration? heldCommandsRemaining() => _holds.remaining();

  /// Whether held commands whose hold has ended still wait for a request to
  /// carry them.
  bool hasReleasedHeldCommands() => _holds.hasReleasedCommands();

  /// Releases every held command at once, for the last round before the app
  /// goes to the background. Returns whether commands were held.
  bool releaseHeldCommands() => _holds.release();

  /// Binds the local data to the signed-in account. Data of another account
  /// is wiped first, `null` wipes everything including the device id. Does
  /// not wait for a running round: its response no longer matches the token
  /// and generation and is dropped. `null` also cancels a running request.
  /// Until the stored account is [accountId], for example after a failed
  /// wipe, rounds and writes do nothing.
  Future<void> adoptAccount(String? accountId) {
    if (accountId == null) {
      _requestCancelToken?.cancel();
    }
    if (accountId != _expectedAccountId) {
      _accountSession = accountId == null ? null : Object();
    }
    _expectedAccountId = accountId;
    return _accountOperations.add(() async {
      final wiped = await _database.transaction(() async {
        if (accountId == null) {
          await _local.wipe();
          return true;
        }
        return _local.adoptAccount(accountId);
      });
      if (wiped) {
        _resetInMemoryState();
      }
    });
  }

  /// Whether the first sync of the signed-in account has completed, so its
  /// data can be shown and [write] accepts changes.
  Stream<bool> watchFirstSyncCompleted() =>
      _local.watchState().map(_isReady).distinct();

  /// When the device last received everything up to the last page, by its own
  /// clock, `null` before that and for data of another account.
  Stream<DateTime?> watchLastSyncedAt() => _local
      .watchState()
      .map(
        (state) => switch (state.lastSyncedAt) {
          final milliseconds? when _isExpectedAccount(state) =>
            DateTime.fromMillisecondsSinceEpoch(milliseconds),
          _ => null,
        },
      )
      .distinct();

  Future<int> pendingCommandCount() => _local.commandCount();

  /// The number of records with queued changes that are not held back. Counts
  /// held ones when their hold ends by itself. After [releaseHeldCommands] or
  /// a round that released them, only listening again finds them at once.
  Stream<int> watchWaitingChangeCount() =>
      _watchSendable(_sendableRecordCount).distinct();

  /// The records of [dataType] in the scope that [watchWaitingChangeCount]
  /// counts, by the same rules.
  Stream<Set<String>> watchWaitingRecordIds({
    required String scopeId,
    required String dataType,
  }) =>
      _watchSendable(() => _sendableRecordIds(scopeId, dataType))
          .distinct(setEquals);

  /// The commands of the scope still queued, also held ones and those a
  /// running request carries, `null` when none is. Throws
  /// [SyncNotReadyException] like [write], so data of another or a deleted
  /// account never looks like an empty queue.
  Future<SyncWaitingCommands?> waitingCommands(String scopeId) async {
    await _accountOperations.idle;
    return _database.transaction(() async {
      if (!_isReady(await _local.readState())) {
        throw const SyncNotReadyException();
      }
      final firstSequence = _database.syncCommands.sequence.min();
      final lastSequence = _database.syncCommands.sequence.max();
      final row =
          await (_database.selectOnly(_database.syncCommands)
                ..addColumns([firstSequence, lastSequence])
                ..where(_database.syncCommands.scopeId.equals(scopeId)))
              .getSingle();
      return switch ((row.read(firstSequence), row.read(lastSequence))) {
        (final first?, final last?) => (
          firstSequence: first,
          lastSequence: last,
        ),
        _ => null,
      };
    });
  }

  /// The poll interval the server last sent, `null` before its first
  /// readable response.
  Future<Duration?> pollInterval() async =>
      switch ((await _local.readState()).pollIntervalSeconds) {
        final seconds? => Duration(seconds: seconds),
        null => null,
      };

  /// The interval of the signs of life on the live channel. Only in memory,
  /// so the built-in value applies until the first response after a start.
  Duration get liveHeartbeat => _liveHeartbeat;

  /// The window to spread reconnects over after the live channel ended
  /// unannounced. Only in memory like [liveHeartbeat].
  Duration get liveReconnectWindow => _liveReconnectWindow;

  /// The device id of the signed-in account, `null` while signed out or while
  /// the local data does not belong to that account.
  Future<String?> deviceId() async {
    await _accountOperations.idle;
    final state = await _local.readState();
    return _isExpectedAccount(state) ? state.deviceId : null;
  }

  Stream<List<SyncNotice>> watchNotices() =>
      (_database.select(_database.syncNotices)
            ..orderBy([(notice) => OrderingTerm.asc(notice.id)]))
          .watch()
          .map((notices) => [for (final notice in notices) _toNotice(notice)]);

  Future<void> dismissNotice(int id) => (_database.delete(
    _database.syncNotices,
  )..where((notice) => notice.id.equals(id))).go();

  Future<void> dismissRemovedScopeNotice(String scopeId) =>
      (_database.delete(_database.syncNotices)..where(
            (notice) =>
                notice.kind.equals(SyncNoticeKind.removedScope.name) &
                notice.scopeId.equals(scopeId),
          ))
          .go();

  /// Whether the signed-in account has left or deleted the scope, on any of its
  /// devices. Known before the scope disappears from the local data, and only
  /// until the scope returns, the session ends or the app restarts.
  bool wasRemovedByOwnAccount(String scopeId) =>
      _scopesRemovedByOwnAccount.contains(scopeId);

  Stream<List<SyncMember>> watchMembers(String scopeId) =>
      (_database.select(_database.syncMembers)
            ..where((member) => member.scopeId.equals(scopeId))
            ..orderBy([(member) => OrderingTerm.asc(member.memberId)]))
          .watch();

  /// Makes the next round fetch the full state, for example after an app
  /// update that knows new data types or fields.
  Future<void> discardToken() => _database.transaction(_local.discardToken);

  /// Runs one round. Calls during a running round share exactly one
  /// follow-up round. With [releaseHeldCommands] the round releases every held
  /// command in the transaction that reads the queue, so no hold extended
  /// before the request keeps one back.
  Future<SyncRoundOutcome> runRound({bool releaseHeldCommands = false}) {
    final runningRound = _runningRound;
    if (runningRound == null) {
      final round = _runRound(releaseHeldCommands).whenComplete(() {
        _runningRound = null;
      });
      _runningRound = round;
      return round;
    }
    return _followUpRound ??= runningRound
        .then<void>((_) {}, onError: (Object _) {})
        .then((_) {
          _followUpRound = null;
          return runRound(releaseHeldCommands: releaseHeldCommands);
        });
  }

  Future<void> dispose() => _commandsQueued.close();

  Future<SyncRoundOutcome> _runRound(bool releaseHeldCommands) async {
    await _accountOperations.idle;
    final start = _clock.now();
    final log = _RoundLog();
    final outcome = await _runRoundCatchingErrors(log, releaseHeldCommands);
    _talker.info(log.describe(outcome, _clock.now().difference(start)));
    return outcome;
  }

  Future<SyncRoundOutcome> _runRoundCatchingErrors(
    _RoundLog log,
    bool releaseHeldCommands,
  ) async {
    try {
      return await _runRoundSteps(log, releaseHeldCommands);
    } on Object catch (error, stackTrace) {
      _talker.handle(error, stackTrace, 'A sync round failed');
      if (error is! Exception) {
        await _crashReporter.reportProblem('A sync round failed unexpectedly');
      }
      return const SyncRoundOutcome.failed();
    }
  }

  Future<SyncRoundOutcome> _runRoundSteps(
    _RoundLog log,
    bool releaseHeldCommands,
  ) async {
    while (true) {
      final planned = await _database.transaction(() async {
        await _forgetHeldCommandsNoLongerQueued();
        if (releaseHeldCommands) {
          _holds.release();
        }
        final inputs = await _readRequestInputs();
        if (!_isExpectedAccount(inputs.state) ||
            inputs.state.deviceId == null) {
          return null;
        }
        final request = _planRequest(inputs);
        // In the transaction that reads them, so a withdraw either runs
        // before and removes them or after and finds them carried.
        _holds.forget([for (final command in request.sentCommands) command.id]);
        return (inputs: inputs, request: request);
      });
      if (planned == null) {
        return const SyncRoundOutcome.notSignedIn();
      }
      final (:inputs, :request) = planned;
      if (request.sentCommands.isNotEmpty || inputs.commands.isEmpty) {
        return _send(request, log);
      }
      await _parkOversizedCommand(inputs.commands.first);
    }
  }

  Future<SyncRoundOutcome> _send(_PlannedRequest request, _RoundLog log) async {
    final sentCommands = request.sentCommands;
    log.sentCommandCount = sentCommands.length;
    final cancelToken = CancelToken();
    _requestCancelToken = cancelToken;
    final timeout = Timer(apiRequestTimeout, cancelToken.cancel);
    final Response<String> response;
    try {
      response = await _apiClient.post<String>(
        '/v1/sync',
        data: request.body.toMap(),
        cancelToken: cancelToken,
        options: syncRequestOptions(
          deviceId: request.state.deviceId,
          responseType: ResponseType.plain,
          contentType: Headers.jsonContentType,
        ),
      );
    } on DioException catch (error) {
      log.traceId = error.requestOptions.apiTraceId;
      return const SyncRoundOutcome.failed();
    } finally {
      timeout.cancel();
      if (identical(_requestCancelToken, cancelToken)) {
        _requestCancelToken = null;
      }
    }
    log.traceId = response.requestOptions.apiTraceId;
    final arrival = _clock.now();
    final body = response.data ?? '';
    if (response.statusCode != 200) {
      return _handleProblem(response, body, request);
    }
    final readResponse = readSyncResponse(body, [
      for (final command in sentCommands) command.id,
    ]);
    if (readResponse == null) {
      await _crashReporter.reportProblem(
        'Received an unreadable sync response',
      );
      return const SyncRoundOutcome.failed();
    }
    log.resultStatuses = [
      for (final result in readResponse.response.results) result.status,
    ];
    _commandLimitAfterTooLarge = null;
    final SyncResponseApplication application;
    final bool current;
    try {
      (application, current) = await _database.transaction(() async {
        final current = await _local.isUnchangedSince(request.state);
        final appliedResponse = await _applier.apply(
          readResponse.response,
          settings: readResponse.settings,
          sentCommands: sentCommands,
          sentState: request.state,
          arrival: arrival,
        );
        await _forgetHeldCommandsNoLongerQueued();
        return (appliedResponse, current);
      });
    } on Object catch (exception, stackTrace) {
      _talker.handle(exception, stackTrace, 'Applying a sync response failed');
      if (++_consecutiveApplyFailures >= _applyFailuresBeforeDiscardingToken) {
        _consecutiveApplyFailures = 0;
        await discardToken();
        await _crashReporter.reportProblem(
          'Applying a sync response failed repeatedly',
        );
      }
      return const SyncRoundOutcome.failed();
    }
    _consecutiveApplyFailures = 0;
    if (current) {
      _adoptLiveSettings(readResponse.settings);
    }
    for (final problem in application.problems) {
      await _crashReporter.reportProblem(problem);
    }
    return SyncRoundOutcome.completed(
      runAgainImmediately: application.runAgainImmediately,
    );
  }

  void _adoptLiveSettings(SyncServerSettings settings) {
    if (settings.liveHeartbeatSeconds case final seconds?) {
      _liveHeartbeat = Duration(seconds: seconds);
    }
    if (settings.liveReconnectWindowSeconds case final seconds?) {
      _liveReconnectWindow = Duration(seconds: seconds);
    }
  }

  Future<_RequestInputs> _readRequestInputs() async {
    final state = await _local.readState();
    final maxCommandsPerRequest =
        state.maxCommandsPerRequest ?? _builtInMaxCommandsPerRequest;
    final commandLimit = min(
      maxCommandsPerRequest,
      _commandLimitAfterTooLarge ?? maxCommandsPerRequest,
    );
    final heldBack = await _heldBackCommands();
    final commands =
        await (_database.select(_database.syncCommands)
              ..where((command) => heldBack?.not() ?? const Constant(true))
              ..orderBy([(command) => OrderingTerm.asc(command.sequence)])
              ..limit(commandLimit))
            .get();
    final oldestCommand =
        await (_database.select(_database.syncCommands)
              ..orderBy([(command) => OrderingTerm.asc(command.sequence)])
              ..limit(1))
            .getSingleOrNull();
    return (
      state: state,
      commands: commands,
      queueLength: await _local.commandCount(),
      oldestCommandTime: oldestCommand?.time,
    );
  }

  /// The held commands and every later command of their records, which waits
  /// behind them so the commands of a record reach the server in order.
  /// `null` while nothing is held.
  Future<Expression<bool>?> _heldBackCommands() async {
    final heldCommandIds = _holds.heldCommandIds();
    if (heldCommandIds.isEmpty) {
      return null;
    }
    final heldCommands = await (_database.select(
      _database.syncCommands,
    )..where((command) => command.id.isIn(heldCommandIds))).get();
    final firstHeldSequenceByRecord = _firstSequenceByRecord(heldCommands);
    if (firstHeldSequenceByRecord.isEmpty) {
      return null;
    }
    final table = _database.syncCommands;
    return Expression.or([
      for (final MapEntry(key: recordId, value: sequence)
          in firstHeldSequenceByRecord.entries)
        table.recordId.equals(recordId) &
            table.sequence.isBiggerOrEqualValue(sequence),
    ]);
  }

  Future<int> _sendableCommandCount() =>
      _countSendableCommands(_database.syncCommands.id.count());

  // Records of different data types can share the id of their scope.
  Future<int> _sendableRecordCount() => _countSendableCommands(
    (_database.syncCommands.dataType + _database.syncCommands.recordId).count(
      distinct: true,
    ),
  );

  Future<Set<String>> _sendableRecordIds(
    String scopeId,
    String dataType,
  ) async {
    final heldBack = await _heldBackCommands();
    final table = _database.syncCommands;
    final query = _database.selectOnly(table, distinct: true)
      ..addColumns([table.recordId])
      ..where(table.scopeId.equals(scopeId) & table.dataType.equals(dataType));
    if (heldBack != null) {
      query.where(heldBack.not());
    }
    return {for (final row in await query.get()) row.read(table.recordId)!};
  }

  Stream<T> _watchSendable<T>(Future<T> Function() read) => readAgainAfterHold(
    changes: _database.select(_database.syncCommands).watch(),
    holdRemaining: heldCommandsRemaining,
    read: read,
  );

  Future<int> _countSendableCommands(Expression<int> count) async {
    final heldBack = await _heldBackCommands();
    final query = _database.selectOnly(_database.syncCommands)
      ..addColumns([count]);
    if (heldBack != null) {
      query.where(heldBack.not());
    }
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// Takes commands in order while the body stays within the size limit, so
  /// no command is sent when the first one does not fit on its own.
  _PlannedRequest _planRequest(_RequestInputs inputs) {
    final state = inputs.state;
    final commands = inputs.commands;
    final correctedNow =
        _clock.now().millisecondsSinceEpoch + state.clockOffsetMilliseconds;
    SyncRequest requestWith(List<SyncRequestCommand> wireCommands) =>
        SyncRequest(
          token: state.token,
          dataTypes: [for (final dataType in _local.dataTypes) dataType.name],
          commands: wireCommands,
          pendingCommandCount: inputs.queueLength,
          oldestPendingCommandAgeSeconds: switch (inputs.oldestCommandTime) {
            final time? => max(0, (correctedNow - time) ~/ 1000),
            null => null,
          },
        );
    final maxRequestBytes = state.maxRequestBytes ?? _builtInMaxRequestBytes;
    var requestBytes = _encodedLength(requestWith(const []).toMap());
    final wireCommands = <SyncRequestCommand>[];
    for (final command in commands) {
      final wireCommand = _toWireCommand(command);
      final addedBytes =
          _encodedLength(wireCommand.toMap()) + (wireCommands.isEmpty ? 0 : 1);
      if (requestBytes + addedBytes > maxRequestBytes) {
        break;
      }
      requestBytes += addedBytes;
      wireCommands.add(wireCommand);
    }
    return (
      state: state,
      sentCommands: commands.sublist(0, wireCommands.length),
      body: requestWith(wireCommands),
    );
  }

  Future<SyncRoundOutcome> _handleProblem(
    Response<String> response,
    String body,
    _PlannedRequest request,
  ) async {
    final readProblem = readProblemDetails(body);
    if (readProblem == null) {
      return const SyncRoundOutcome.failed();
    }
    switch ((response.statusCode, readProblem.problem.type)) {
      case (410, '${apiProblemTypePrefix}account-gone'):
        final wiped = await _database.transaction(() async {
          if (!await _local.isUnchangedSince(request.state)) {
            return false;
          }
          await _local.wipe();
          return true;
        });
        if (!wiped) {
          return const SyncRoundOutcome.completed(runAgainImmediately: false);
        }
        _resetInMemoryState();
        await _signOutAfterAccountGone(request.state.accountId);
        return const SyncRoundOutcome.accountGone();
      case (403, '${apiProblemTypePrefix}app-version-unsupported'):
        return const SyncRoundOutcome.appVersionUnsupported();
      case (413, '${apiProblemTypePrefix}request-too-large')
          when request.sentCommands.isNotEmpty:
        return SyncRoundOutcome.completed(
          runAgainImmediately: await _handleTooLarge(
            readProblem.settings,
            request,
          ),
        );
      case (429, '${apiProblemTypePrefix}rate-limited') ||
          (503, '${apiProblemTypePrefix}service-unavailable'):
        if (readRetryAfter(response.headers) case final delay?) {
          return SyncRoundOutcome.retryAfter(delay);
        }
    }
    return const SyncRoundOutcome.failed();
  }

  // Awaiting this in a round cannot deadlock: the adoptAccount(null) that the
  // sign-out triggers waits only for account operations, never for rounds.
  Future<void> _signOutAfterAccountGone(String? accountId) async {
    if (accountId != _expectedAccountId) {
      return;
    }
    if (!await _signOutOfGoneAccount()) {
      _talker.warning('Signing out after the account was gone failed');
    }
  }

  /// Returns `false` for a response that no longer belongs to the local data.
  Future<bool> _handleTooLarge(
    SyncServerSettings settings,
    _PlannedRequest request,
  ) async {
    final sentCommands = request.sentCommands;
    final (:current, :parkedCommand) = await _database.transaction(() async {
      if (!await _local.isUnchangedSince(request.state)) {
        return (current: false, parkedCommand: false);
      }
      await _local.updateState(
        SyncStatesCompanion(
          maxRequestBytes: Value.absentIfNull(settings.maxRequestBytes),
          maxCommandsPerRequest: Value.absentIfNull(
            settings.maxCommandsPerRequest,
          ),
        ),
      );
      return (
        current: true,
        parkedCommand:
            sentCommands.length == 1 &&
            await _local.park(sentCommands.single, at: _clock.now()),
      );
    });
    if (!current) {
      return false;
    }
    if (parkedCommand) {
      await _crashReporter.reportProblem(
        parkedCommandProblem(sentCommands.single, 'too large'),
      );
    } else if (sentCommands.length > 1) {
      _commandLimitAfterTooLarge = sentCommands.length ~/ 2;
    }
    return true;
  }

  // Removed scopes and parked commands take held commands out of the queue
  // without a request, which would otherwise keep the hold alive.
  Future<void> _forgetHeldCommandsNoLongerQueued() async {
    final withdrawableIds = _holds.withdrawableCommandIds();
    if (withdrawableIds.isEmpty) {
      return;
    }
    final commandId = _database.syncCommands.id;
    final queuedIds =
        await (_database.selectOnly(_database.syncCommands)
              ..addColumns([commandId])
              ..where(commandId.isIn(withdrawableIds)))
            .map((row) => row.read(commandId)!)
            .get();
    _holds.forget(withdrawableIds.difference(queuedIds.toSet()));
  }

  Future<void> _parkOversizedCommand(SyncCommand command) async {
    if (await _database.transaction(
      () => _local.park(command, at: _clock.now()),
    )) {
      await _crashReporter.reportProblem(
        parkedCommandProblem(command, 'too large'),
      );
    }
  }

  bool _isReady(SyncState state) =>
      _isExpectedAccount(state) && state.firstSyncCompleted;

  bool _isExpectedAccount(SyncState state) =>
      state.accountId != null && state.accountId == _expectedAccountId;

  void _resetInMemoryState() {
    _commandLimitAfterTooLarge = null;
    _consecutiveApplyFailures = 0;
    _liveHeartbeat = _builtInLiveHeartbeat;
    _liveReconnectWindow = _builtInLiveReconnectWindow;
    _holds.clear();
    _scopesRemovedByOwnAccount.clear();
  }

  SyncNotice _toNotice(SyncNoticeRow notice) => SyncNotice(
    id: notice.id,
    kind: SyncNoticeKind.values.byName(notice.kind),
    scopeId: notice.scopeId,
    dataType: notice.dataType,
    recordId: notice.recordId,
    commandKind: SyncCommandKind.values.asNameMap()[notice.commandKind],
    reason: notice.reason,
    label: notice.label,
    createdAt: DateTime.fromMillisecondsSinceEpoch(notice.createdAt),
  );
}

class _SyncWriteTransaction implements SyncWriteTransaction {
  _SyncWriteTransaction({
    required this._local,
    required this._clock,
    required SyncState state,
    required this._personalScopeId,
    required this.mayWrite,
    required this.isAccountStatusKnown,
  }) : _clockOffsetMilliseconds = state.clockOffsetMilliseconds,
       lastCommandTime = state.lastCommandTime;

  final SyncLocalData _local;
  final Clock _clock;
  final int _clockOffsetMilliseconds;
  final String? _personalScopeId;
  @override
  final bool mayWrite;
  @override
  final bool isAccountStatusKnown;
  int? lastCommandTime;
  final queuedCommands = <String, SyncHeldRecord>{};
  final recordIdsExemptFromHold = <String>{};

  @override
  String get personalScopeId =>
      _personalScopeId ?? (throw const SyncNotReadyException());

  @override
  Future<String> create({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) {
    dataType.checkLimits(SyncCommandKind.create, fields);
    return _queue(
      SyncCommandKind.create,
      dataType,
      scopeId: scopeId,
      recordId: recordId,
      fields: fields,
    );
  }

  @override
  Future<String> setFields({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) {
    dataType.checkLimits(SyncCommandKind.setFields, fields);
    return _queue(
      SyncCommandKind.setFields,
      dataType,
      scopeId: scopeId,
      recordId: recordId,
      fields: fields,
    );
  }

  @override
  Future<String> delete({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    bool exemptFromHold = false,
  }) {
    if (exemptFromHold) {
      recordIdsExemptFromHold.add(recordId);
    }
    return _queue(
      SyncCommandKind.delete,
      dataType,
      scopeId: scopeId,
      recordId: recordId,
      fields: null,
    );
  }

  @override
  Future<List<SyncQueuedCommand>> queuedCommandsOf({
    required SyncDataType dataType,
    required String recordId,
  }) async {
    final database = _local.database;
    final commands =
        await (database.select(database.syncCommands)
              ..where(
                (command) =>
                    command.dataType.equals(dataType.name) &
                    command.recordId.equals(recordId),
              )
              ..orderBy([(command) => OrderingTerm.asc(command.sequence)]))
            .get();
    final kindsByName = SyncCommandKind.values.asNameMap();
    return [
      for (final command in commands)
        if (kindsByName[command.kind] case final kind?)
          (kind: kind, fields: decodeCommandFields(command)),
    ];
  }

  Future<String> _queue(
    SyncCommandKind kind,
    SyncDataType dataType, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?>? fields,
  }) async {
    final deletesRootRecord =
        kind == SyncCommandKind.delete &&
        dataType.rootScopeKind != null &&
        recordId == scopeId;
    if (!mayWrite && !deletesRootRecord) {
      throw const AccountMayNotWriteException();
    }
    _local.requireRegistered(dataType);
    final time = _nextCommandTime();
    await _local.applyCommand(
      kind,
      dataType,
      scopeId: scopeId,
      recordId: recordId,
      fields: fields,
      time: time,
    );
    final database = _local.database;
    final commandId = newUuid();
    await database
        .into(database.syncCommands)
        .insert(
          SyncCommandsCompanion.insert(
            id: commandId,
            kind: kind.name,
            scopeId: scopeId,
            dataType: dataType.name,
            recordId: recordId,
            fields: Value(fields == null ? null : jsonEncode(fields)),
            time: time,
          ),
        );
    queuedCommands[commandId] = (scopeId: scopeId, recordId: recordId);
    return commandId;
  }

  // A small backward jump of the clock keeps the time of the previous
  // command, so an action never loses against the one before it.
  int _nextCommandTime() {
    final now = _clock.now().millisecondsSinceEpoch + _clockOffsetMilliseconds;
    final previous = lastCommandTime;
    final time =
        previous != null &&
            now < previous &&
            previous - now <= _clockJumpTolerance.inMilliseconds
        ? previous
        : now;
    lastCommandTime = time;
    return time;
  }
}

class _SyncLocalRestore implements SyncLocalRestore {
  _SyncLocalRestore(this._local, this._serverFieldsByRecord);

  final SyncLocalData _local;
  final Map<String, Map<String, Object?>> _serverFieldsByRecord;

  @override
  Future<void> restoreRecord({
    required SyncDataType dataType,
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) {
    _local.requireRegistered(dataType);
    return dataType.writeServerRecord(
      _local.database,
      scopeId: scopeId,
      recordId: recordId,
      fields: _serverFieldsByRecord[recordId] ?? fields,
    );
  }
}

/// Collects what the log entry of a round tells, never contents or ids of
/// records.
class _RoundLog {
  var sentCommandCount = 0;
  String? traceId;
  List<SyncResultStatus> resultStatuses = const [];

  String describe(SyncRoundOutcome outcome, Duration duration) {
    final resultCounts = [
      for (final status in SyncResultStatus.values)
        if (resultStatuses.where((resultStatus) => resultStatus == status)
            case Iterable(:final length) when length > 0)
          '${status.name} $length',
    ];
    return 'Sync round ${_outcomeName(outcome)} in '
        '${duration.inMilliseconds} ms with $sentCommandCount sent commands, '
        'results: ${resultCounts.isEmpty ? 'none' : resultCounts.join(', ')}, '
        'trace id ${traceId ?? 'none'}';
  }

  String _outcomeName(SyncRoundOutcome outcome) => switch (outcome) {
    SyncRoundCompleted() => 'completed',
    SyncRoundNotSignedIn() => 'notSignedIn',
    SyncRoundRetryAfter() => 'retryAfter',
    SyncRoundFailed() => 'failed',
    SyncRoundAccountGone() => 'accountGone',
    SyncRoundAppVersionUnsupported() => 'appVersionUnsupported',
  };
}

Map<String, int> _firstSequenceByRecord(List<SyncCommand> commands) {
  final firstSequenceByRecord = <String, int>{};
  for (final command in commands) {
    firstSequenceByRecord.update(
      command.recordId,
      (sequence) => min(sequence, command.sequence),
      ifAbsent: () => command.sequence,
    );
  }
  return firstSequenceByRecord;
}

int _encodedLength(Object? json) => utf8.encode(jsonEncode(json)).length;

SyncRequestCommand _toWireCommand(SyncCommand command) => SyncRequestCommand(
  id: command.id,
  kind: command.kind,
  scopeId: command.scopeId,
  dataType: command.dataType,
  recordId: command.recordId,
  time: command.time,
  fields: decodeCommandFields(command),
);
