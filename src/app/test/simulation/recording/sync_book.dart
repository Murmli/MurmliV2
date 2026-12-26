import 'dart:collection';
import 'dart:convert';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import 'open_exchanges.dart';
import 'token_state.dart';

/// What the server decided about a command. A repetition carries the status
/// and the reason of the original decision.
class RecordedResult {
  const RecordedResult({
    required this.command,
    required this.status,
    required this.reason,
  });

  final SyncRequestCommand command;
  final SyncResultStatus status;
  final SyncRejectionReason? reason;

  bool get isFinal => switch (status) {
    SyncResultStatus.applied ||
    SyncResultStatus.ignored ||
    SyncResultStatus.rejected => true,
    SyncResultStatus.failed ||
    SyncResultStatus.accepted ||
    SyncResultStatus.alreadyProcessed => false,
  };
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
    required this.commands,
    required this.response,
    required this.isReceived,
  });

  final String deviceName;
  final List<SyncRequestCommand> commands;

  /// Null for every status code except 200.
  final RecordedResponse? response;

  /// False if the answer of the server never reached the device.
  final bool isReceived;
}

class SyncBook {
  final _exchanges = <SyncExchange>[];
  final _finallyAnsweredIds = <String>{};

  final openExchanges = OpenExchanges();
  late final exchanges = UnmodifiableListView(_exchanges);

  void record({
    required String deviceName,
    required Object? request,
    required int statusCode,
    required String responseBody,
    required bool isReceived,
  }) {
    final commands = SyncRequestMapper.fromMap(request! as Map<String, Object?>)
        .commands;
    _exchanges.add(
      SyncExchange(
        deviceName: deviceName,
        commands: commands,
        response: statusCode == 200
            ? _withoutToken(
                SyncResponseMapper.fromMap(
                  jsonDecode(responseBody) as Map<String, Object?>,
                ),
                commands,
              )
            : null,
        isReceived: isReceived,
      ),
    );
  }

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
    final wasFinallyAnswered = _finallyAnsweredIds.contains(command.id);
    if (isRepetition && !wasFinallyAnswered) {
      throw StateError(
        'The server calls command ${command.id} already processed, but never '
        'gave it a final result',
      );
    }
    if (!isRepetition && wasFinallyAnswered) {
      throw StateError(
        'The server answered the repeated command ${command.id} with '
        '${result.status.name} instead of already processed',
      );
    }
    final recorded = RecordedResult(
      command: command,
      status: isRepetition ? original!.status : result.status,
      reason: isRepetition ? original!.reason : result.reason,
    );
    if (recorded.isFinal) {
      _finallyAnsweredIds.add(command.id);
    }
    return recorded;
  }
}
