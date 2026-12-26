import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../recording/sync_book.dart';

/// The server forgets the deletions from before a clock jump. A device that did
/// not learn of one has to get the whole state of its scope instead.
class FullStateRule {
  final _deletionIds = <String>{};

  /// The scope of every deletion, in their order.
  final _deletedFrom = <String>[];
  var _forgottenCount = 0;

  /// How many deletions the last answer to each device knew.
  final _knownCounts = <String, int>{};

  /// Has to see every result in its order, also those of the server's writes.
  void noteResult(RecordedResult result) {
    final RecordedResult(:command, :status) = result;
    if (command.kind == 'delete' &&
        status == SyncResultStatus.applied &&
        _deletionIds.add(command.id)) {
      _deletedFrom.add(command.scopeId);
    }
  }

  void noteClockJump() => _forgottenCount = _deletedFrom.length;

  /// Has to see every received answer after its results. The [keptScopeIds]
  /// are those the device had before the answer and still has to have.
  List<String> check(
    SyncExchange exchange,
    RecordedResponse response, {
    required Iterable<String> keptScopeIds,
  }) {
    final SyncExchange(:deviceName, :hasToken) = exchange;
    final missedScopeIds = _deletedFrom
        .take(_forgottenCount)
        .skip(_knownCounts[deviceName] ?? 0)
        .toSet();
    _knownCounts[deviceName] = _deletedFrom.length;
    final fullScopeIds = {
      for (final block in response.scopes)
        if (block.fullState) block.scopeId,
    };
    return [
      // Without a token the device gets everything anyway.
      if (hasToken)
        for (final scopeId in keptScopeIds)
          if (missedScopeIds.contains(scopeId) &&
              !fullScopeIds.contains(scopeId))
            'full state: $deviceName: the answer lacks the full state of the '
                'scope $scopeId, although the server forgot a deletion there',
    ];
  }
}
