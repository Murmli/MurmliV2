import 'dart:collection';
import 'dart:convert';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../checks/expected_rows.dart';
import 'account_access/account_access_history.dart';
import 'membership/membership_operation.dart';
import 'open_exchanges.dart';
import 'order/event_span.dart';
import 'parking/parking_rule.dart';
import 'repetition_rule.dart';
import 'token_state.dart';

/// What the server decided about a command. A repetition carries the status
/// and the reason of the original decision.
class RecordedResult {
  const RecordedResult({
    required this.command,
    required this.status,
    required this.reason,
    this.isRepetition = false,
  });

  final SyncRequestCommand command;
  final SyncResultStatus status;
  final SyncRejectionReason? reason;

  /// The server decided in the answer to another request.
  final bool isRepetition;

  bool get isFinal => switch (status) {
    SyncResultStatus.applied ||
    SyncResultStatus.ignored ||
    SyncResultStatus.rejected => true,
    SyncResultStatus.failed ||
    SyncResultStatus.accepted ||
    SyncResultStatus.alreadyProcessed => false,
  };

  bool get isAppliedListCreation =>
      command.isListCreation && status == SyncResultStatus.applied;

  /// No cleanup forgets the decision about such a command.
  bool get isAppliedListDeletion =>
      command.isListDeletion && status == SyncResultStatus.applied;
}

/// The content of a response without its token.
class RecordedResponse {
  const RecordedResponse({
    required this.results,
    required this.scopes,
    required this.removedScopes,
    required this.coversAllScopes,
    required this.tokenState,
    required this.serverTime,
  });

  final List<RecordedResult> results;
  final List<SyncScopeBlock> scopes;
  final List<SyncRemovedScope> removedScopes;
  final bool coversAllScopes;
  final TokenState tokenState;

  /// In Unix milliseconds.
  final int serverTime;
}

/// One request to `/v1/sync` and its answer. Neither token is kept, so that no
/// failure output can contain one.
class SyncExchange {
  const SyncExchange({
    required this.deviceName,
    required this.userName,
    required this.hasToken,
    required this.commands,
    required this.response,
    required this.isReceived,
    required this.parkedCommand,
    required this.span,
  });

  final String deviceName;

  final String userName;

  /// Whether the request carried a token.
  final bool hasToken;
  final List<SyncRequestCommand> commands;

  /// Null for every status code except 200.
  final RecordedResponse? response;

  /// False if the answer of the server never reached the device or if the app
  /// had to drop it.
  final bool isReceived;

  /// The command the app had to park with this answer. The simulated network
  /// kept it from the server, so [commands] does not contain it.
  final SyncRequestCommand? parkedCommand;

  final EventSpan span;
}

class SyncBook {
  final _exchanges = <SyncExchange>[];
  final _membershipOperations = <MembershipOperation>[];
  final _repetitionRule = RepetitionRule();
  final _parkingRule = ParkingRule();
  var _tick = 0;

  final openExchanges = OpenExchanges();

  final accountAccess = AccountAccessHistory();

  late final exchanges = UnmodifiableListView(_exchanges);

  /// In the order in which their answers arrived.
  late final membershipOperations = UnmodifiableListView(_membershipOperations);

  /// The next moment of the order in which requests begin and end.
  int takeTick() => ++_tick;

  void recordOperation(MembershipOperation operation) =>
      _membershipOperations.add(operation);

  /// [precedingCount] is the number of exchanges the book had when the request
  /// began, by default all of them. [isAnotherOpen] tells that another request
  /// of the device still waits for its record. The [failure] is the result the
  /// simulated network added to the answer. Without a [span] the request begins
  /// and ends now.
  void record({
    required String deviceName,
    required String userName,
    required Object? request,
    required int statusCode,
    required String responseBody,
    required bool isReceived,
    int? precedingCount,
    bool isAnotherOpen = false,
    DeliveredFailure? failure,
    EventSpan? span,
  }) {
    final SyncRequest(:token, :commands) = SyncRequestMapper.fromMap(
      request! as Map<String, Object?>,
    );
    final response = statusCode == 200
        ? SyncResponseMapper.fromMap(
            jsonDecode(responseBody) as Map<String, Object?>,
          )
        : null;
    final recorded = response == null
        ? null
        : _withoutToken(response, commands);
    _repetitionRule.check(
      deviceName,
      response?.results ?? const [],
      position: (
        index: _exchanges.length,
        precedingCount: precedingCount ?? _exchanges.length,
      ),
      isAnotherOpen: isAnotherOpen,
    );
    _exchanges.add(
      SyncExchange(
        deviceName: deviceName,
        userName: userName,
        hasToken: token != null,
        commands: commands,
        response: recorded,
        isReceived: isReceived,
        parkedCommand: recorded != null && isReceived
            ? _parkedCommand(failure, recorded)
            : null,
        span: span ?? EventSpan(takeTick(), takeTick()),
      ),
    );
  }

  /// Over all accounts of the run.
  List<SyncRequestCommand> parkedCommandsOf(String deviceName) => [
    for (final exchange in _exchanges)
      if (exchange.deviceName == deviceName) ?exchange.parkedCommand,
  ];

  /// A removed scope takes its commands along before the app counts a failure.
  SyncRequestCommand? _parkedCommand(
    DeliveredFailure? failure,
    RecordedResponse response,
  ) =>
      failure != null &&
          !response.removedScopes.any(
            (scope) => scope.scopeId == failure.command.scopeId,
          ) &&
          _parkingRule.parksAfter(failure)
      ? failure.command
      : null;

  /// Has to run right after the cleanup that follows a clock jump, while no
  /// request is open.
  void noteClockJump() => _repetitionRule.forgetDecisions(
    keptCommandIds: {
      for (final exchange in _exchanges)
        for (final result in exchange.response?.results ?? <RecordedResult>[])
          if (result.isAppliedListDeletion) result.command.id,
    },
  );

  /// Has to run while no request is open.
  void noteServerSnapshot() => _repetitionRule.noteServerSnapshot();

  /// Has to run while no request is open.
  void noteServerRestore() => _repetitionRule.noteServerRestore();

  RecordedResponse _withoutToken(
    SyncResponse response,
    List<SyncRequestCommand> commands,
  ) => RecordedResponse(
    results: [
      for (final (index, result) in response.results.indexed)
        _resolve(result, commands.elementAtOrNull(index)),
    ],
    scopes: response.scopes,
    removedScopes: response.removedScopes,
    coversAllScopes: response.coversAllScopes,
    tokenState: TokenState.decode(response.token),
    serverTime: response.serverTime,
  );

  RecordedResult _resolve(
    SyncCommandResult result,
    SyncRequestCommand? command,
  ) {
    if (command == null || command.id != result.commandId) {
      throw StateError(
        'The server answered command ${result.commandId} at the position of '
        'command ${command?.id}',
      );
    }
    final isRepetition = result.status == SyncResultStatus.alreadyProcessed;
    final original = result.original;
    if (isRepetition && original == null) {
      throw StateError(
        'The server repeated command ${command.id} without its original result',
      );
    }
    return RecordedResult(
      command: command,
      status: isRepetition ? original!.status : result.status,
      reason: isRepetition ? original!.reason : result.reason,
      isRepetition: isRepetition,
    );
  }
}
