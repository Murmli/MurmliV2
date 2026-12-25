import 'dart:collection';
import 'dart:convert';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

/// What the server decided about a command. A repetition carries the status
/// and the reason of the original decision.
class RecordedResult {
  const RecordedResult({
    required this.command,
    required this.status,
    required this.reason,
    required this.isRepetition,
  });

  final SyncRequestCommand command;
  final SyncResultStatus status;
  final SyncRejectionReason? reason;
  final bool isRepetition;
}

/// The content of a response without its token.
class RecordedResponse {
  const RecordedResponse({
    required this.results,
    required this.scopes,
    required this.removedScopes,
    required this.coversAllScopes,
    required this.hasMore,
    required this.serverTime,
  });

  final List<RecordedResult> results;
  final List<SyncScopeBlock> scopes;
  final List<SyncRemovedScope> removedScopes;
  final bool coversAllScopes;
  final bool hasMore;

  /// Unix milliseconds of the server clock.
  final int serverTime;
}

/// One request to `/v1/sync` and its answer. The book is printed, so neither
/// the token of the request nor the one of the response is kept.
class SyncExchange {
  const SyncExchange({
    required this.deviceName,
    required this.statusCode,
    required this.commands,
    required this.response,
  });

  final String deviceName;
  final int statusCode;
  final List<SyncRequestCommand> commands;

  /// Null for every status code except 200.
  final RecordedResponse? response;
}

class SyncBook {
  final _exchanges = <SyncExchange>[];

  late final exchanges = UnmodifiableListView(_exchanges);

  void record({
    required String deviceName,
    required Object? request,
    required int statusCode,
    required String responseBody,
  }) {
    final commands = SyncRequestMapper.fromMap(request! as Map<String, Object?>)
        .commands;
    _exchanges.add(
      SyncExchange(
        deviceName: deviceName,
        statusCode: statusCode,
        commands: commands,
        response: statusCode == 200
            ? _withoutToken(
                SyncResponseMapper.fromMap(
                  jsonDecode(responseBody) as Map<String, Object?>,
                ),
                commands,
              )
            : null,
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
    hasMore: response.hasMore,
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
