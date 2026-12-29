import '../../recording/membership/membership_operation.dart';

/// Before a device asks to change who is in a list, it sends every command of
/// that list, also one it holds back for an undo.
class WaitingCommandRule {
  final _seenOperationIds = <String>{};

  /// Has to see every operation of all devices in their order.
  List<String> check(MembershipOperation operation) {
    final MembershipOperation(
      :deviceName,
      :kind,
      :scopeId,
      :operationId,
      :waitingCommandIds,
    ) = operation;
    final isRepetition =
        operationId != null && !_seenOperationIds.add(operationId);
    return [
      if (!isRepetition)
        for (final commandId in waitingCommandIds)
          'operations: $deviceName: requested ${kind.name} in the scope '
              '$scopeId although command $commandId of the scope still waited',
    ];
  }
}
