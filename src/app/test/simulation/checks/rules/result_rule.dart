import '../../recording/sync_book.dart';

/// Every command has one result per request, and its final result never
/// changes, unless a clock jump makes the server forget it.
class ResultRule {
  /// The final result of each command.
  final _decisions = <String, RecordedResult>{};

  void noteClockJump() =>
      _decisions.removeWhere((_, decision) => !decision.isAppliedListDeletion);

  /// Has to see the answered exchanges of each device in their order.
  List<String> check(SyncExchange exchange, RecordedResponse response) {
    final failures = [
      for (final command in exchange.commands.skip(response.results.length))
        'results: ${exchange.deviceName}: command ${command.id} '
            '(${command.kind} ${command.dataType} ${command.recordId}) was '
            'sent without a result',
    ];
    for (final result in response.results) {
      if (!result.isFinal) {
        continue;
      }
      final commandId = result.command.id;
      final decision = _describe(result);
      final earlier = _describe(
        _decisions.putIfAbsent(commandId, () => result),
      );
      if (earlier != decision) {
        failures.add(
          'results: ${exchange.deviceName}: command $commandId was '
          '$earlier and is now $decision',
        );
      }
    }
    return failures;
  }
}

String _describe(RecordedResult result) =>
    [result.status.name, ?result.reason?.name].join(' ');
