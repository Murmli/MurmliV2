import 'package:app/app/core/sync/protocol/sync_response.dart';

/// The place of an exchange in the book: its own [index] and how many exchanges
/// the book had when the request began. Every one of those ended before.
typedef ExchangePosition = ({int index, int precedingCount});

/// The server decides about a command once and calls every repetition already
/// processed. Requests that overlapped may have been processed in either order,
/// whichever answer came first.
class RepetitionRule {
  var _decisions = <String, ExchangePosition>{};
  var _decisionsInSnapshot = <String, ExchangePosition>{};

  /// The repetitions of each device that lack their decision so far.
  final _unexplained =
      <String, List<({String commandId, ExchangePosition position})>>{};

  /// Afterwards the server has to decide anew about every command except
  /// [keptCommandIds]. No request may be open.
  void forgetDecisions({required Set<String> keptCommandIds}) => _decisions
      .removeWhere((commandId, _) => !keptCommandIds.contains(commandId));

  void noteServerSnapshot() => _decisionsInSnapshot = {..._decisions};

  /// Has to run while no request is open.
  void noteServerRestore() => _decisions = {..._decisionsInSnapshot};

  /// Throws a [StateError] if the server broke the rule. With
  /// [isAnotherOpen] a decision can still follow in the answer to another
  /// request of the device.
  void check(
    String deviceName,
    List<SyncCommandResult> results, {
    required ExchangePosition position,
    required bool isAnotherOpen,
  }) {
    final unexplained = _unexplained.putIfAbsent(deviceName, () => []);
    for (final SyncCommandResult(commandId: commandId!, :status) in results) {
      if (status == SyncResultStatus.alreadyProcessed) {
        unexplained.add((commandId: commandId, position: position));
        continue;
      }
      final isDecision = switch (status) {
        SyncResultStatus.applied ||
        SyncResultStatus.ignored ||
        SyncResultStatus.rejected => true,
        _ => false,
      };
      final decision = _decisions[commandId];
      if (decision != null &&
          (isDecision || decision.index < position.precedingCount)) {
        throw StateError(
          'The server answered the repeated command $commandId with '
          '${status.name} instead of already processed',
        );
      }
      if (isDecision) {
        _decisions[commandId] = position;
      }
    }
    unexplained.removeWhere((repetition) {
      final decision = _decisions[repetition.commandId];
      return decision != null &&
          decision.precedingCount <= repetition.position.index;
    });
    if (unexplained.isNotEmpty && !isAnotherOpen) {
      throw StateError(
        'The server calls command ${unexplained.first.commandId} already '
        'processed, but never gave it a final result or had to forget it',
      );
    }
  }
}
