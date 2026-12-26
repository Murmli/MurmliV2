import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../checks/expected_rows.dart';
import '../../recording/sync_book.dart';

enum RestoreEffect { restore, lostList, commandDecidedAnew }

/// The effects that show in the answers. A list is lost if it existed at the
/// restore, but not in the snapshot.
Iterable<RestoreEffect> restoreEffectsIn(
  List<SyncExchange> exchanges, {
  required int exchangeCountAtSnapshot,
  required int exchangeCountAtRestore,
}) sync* {
  final known = _decisionsIn(exchanges.take(exchangeCountAtSnapshot));
  final forgotten = _decisionsIn(
    exchanges.take(exchangeCountAtRestore).skip(exchangeCountAtSnapshot),
  )..removeWhere((commandId, _) => known.containsKey(commandId));
  final later = _decisionsIn(exchanges.skip(exchangeCountAtRestore));

  Set<String> listsWithApplied(String kind) => {
    for (final RecordedResult(:command, :status) in forgotten.values)
      if (command.dataType == shoppingList &&
          command.kind == kind &&
          status == SyncResultStatus.applied)
        command.scopeId,
  };
  for (final _ in listsWithApplied(
    'create',
  ).difference(listsWithApplied('delete'))) {
    yield RestoreEffect.lostList;
  }
  for (final _ in forgotten.keys.where(later.containsKey)) {
    yield RestoreEffect.commandDecidedAnew;
  }
}

/// The final results by the id of their command.
Map<String, RecordedResult> _decisionsIn(Iterable<SyncExchange> exchanges) => {
  for (final exchange in exchanges)
    for (final result in exchange.response?.results ?? const <RecordedResult>[])
      if (result.isFinal) result.command.id: result,
};
