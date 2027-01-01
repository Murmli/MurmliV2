import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../checks/expected_rows.dart';
import '../../device/simulated_device.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import 'account_access.dart';

enum AccountAccessChangeKind {
  lostWriting,
  regainedWriting,
  lostSharing,
  regainedSharing,
  lostTakingOver,
  regainedTakingOver,
}

enum AccountAccessEffect {
  /// The app refused a change, because the device knew of the loss.
  refusedChange,
  refusedTakeBack,
  keptSetting,

  /// The app sent a kept setting on its own once the account could write again.
  transferredSetting,

  /// The server applied a command of a device it had rejected one of before.
  appliedAfterReturn,
  memberChangeWhileOwnerMayNotWrite,
  ownListDeletedWithoutRights,
  listLeftWithoutRights,

  /// At the end of the run, over all accounts.
  endedWithAllRights,
  endedWithMissingRight,
}

/// What a change of the rights ran beside, each for the same account.
enum AccountAccessOverlap { changeBesideExchange, changeBesideOperation }

Iterable<AccountAccessChangeKind> accountAccessChangesIn(
  List<RecordedAccountAccess> recorded,
) sync* {
  final latest = <String, AccountAccess>{};
  for (final (:userName, :access, :isNewAccount, span: _) in recorded) {
    final previous = latest[userName] ?? fullAccountAccess;
    latest[userName] = access;
    if (isNewAccount) {
      continue;
    }
    if (previous.mayWrite != access.mayWrite) {
      yield access.mayWrite
          ? AccountAccessChangeKind.regainedWriting
          : AccountAccessChangeKind.lostWriting;
    }
    if (previous.mayShare != access.mayShare) {
      yield access.mayShare
          ? AccountAccessChangeKind.regainedSharing
          : AccountAccessChangeKind.lostSharing;
    }
    if (previous.mayTakeOverOwnership != access.mayTakeOverOwnership) {
      yield access.mayTakeOverOwnership
          ? AccountAccessChangeKind.regainedTakingOver
          : AccountAccessChangeKind.lostTakingOver;
    }
  }
}

/// A change counts once for each kind of request it ran beside.
Iterable<AccountAccessOverlap> accountAccessOverlapsIn(
  SyncBook book,
  List<RecordedAccountAccess> recorded,
) sync* {
  for (final (:userName, :span, :isNewAccount, access: _) in recorded) {
    if (isNewAccount) {
      continue;
    }
    if (book.exchanges.any(
      (exchange) =>
          exchange.userName == userName &&
          exchange.response != null &&
          exchange.span.overlaps(span),
    )) {
      yield AccountAccessOverlap.changeBesideExchange;
    }
    if (book.membershipOperations.any(
      (operation) =>
          operation.userName == userName && operation.span.overlaps(span),
    )) {
      yield AccountAccessOverlap.changeBesideOperation;
    }
  }
}

/// The effects that only the device shows.
Iterable<AccountAccessEffect> accountAccessEffectsOn(SimulatedDevice device) {
  final SimulatedDevice(:changes, :rejectedSettings) = device;
  return [
    for (final (effect, count) in [
      (AccountAccessEffect.refusedChange, changes.refusedChangeCount),
      (AccountAccessEffect.refusedTakeBack, changes.refusedUndoCount),
      (AccountAccessEffect.keptSetting, rejectedSettings.keptCount),
      (
        AccountAccessEffect.transferredSetting,
        rejectedSettings.transferredCount,
      ),
    ])
      ...List.filled(count, effect),
  ];
}

/// The effects that show in what the server decided. Each counts only if the
/// rights are certain, whatever order the server chose.
Iterable<AccountAccessEffect> accountAccessEffectsIn(
  SyncBook book,
  List<RecordedAccountAccess> recorded,
) sync* {
  final history = AccountAccessHistory();
  final latest = <String, AccountAccess>{};
  for (final (:userName, :access, :span, isNewAccount: _) in recorded) {
    history.noteChange(userName, access, span: span);
    latest[userName] = access;
  }

  yield* _appliedAfterReturn(book.exchanges, recorded);
  yield* _memberChanges(book, history);
  for (final exchange in book.exchanges) {
    for (final RecordedResult(:command) in _newlyAppliedIn(exchange)) {
      if (command.isListDeletion &&
          history.lacksAllDuring(exchange.userName, exchange.span)) {
        yield AccountAccessEffect.ownListDeletedWithoutRights;
      }
    }
  }
  final countedOperationIds = <String>{};
  for (final operation in book.membershipOperations) {
    if (operation.kind == MembershipOperationKind.leave &&
        operation.isApplied &&
        countedOperationIds.add(operation.operationId!) &&
        history.lacksAllDuring(operation.userName, operation.span)) {
      yield AccountAccessEffect.listLeftWithoutRights;
    }
  }
  yield latest.values.every((access) => access == fullAccountAccess)
      ? AccountAccessEffect.endedWithAllRights
      : AccountAccessEffect.endedWithMissingRight;
}

/// At most once for each time the server starts to reject the commands of a
/// device.
Iterable<AccountAccessEffect> _appliedAfterReturn(
  List<SyncExchange> exchanges,
  List<RecordedAccountAccess> recorded,
) sync* {
  final rejectedDevices = <({String deviceName, int accountNumber})>{};
  for (final exchange in exchanges) {
    final device = (
      deviceName: exchange.deviceName,
      accountNumber: recorded
          .where(
            (entry) =>
                entry.isNewAccount &&
                entry.userName == exchange.userName &&
                entry.span.endedBefore(exchange.span),
          )
          .length,
    );
    final isWriteApplied = _newlyAppliedIn(exchange)
        .any((result) => !result.command.isListDeletion);
    if (isWriteApplied && rejectedDevices.remove(device)) {
      yield AccountAccessEffect.appliedAfterReturn;
    }
    if (exchange.isReceived &&
        _resultsOf(exchange).any(
          (result) => result.reason == SyncRejectionReason.accountMayNotWrite,
        )) {
      rejectedDevices.add(device);
    }
  }
}

Iterable<AccountAccessEffect> _memberChanges(
  SyncBook book,
  AccountAccessHistory history,
) sync* {
  // An answer may show the owner from before an operation that ran beside it.
  final owners = [
    for (final exchange in book.exchanges)
      for (final block in exchange.response?.scopes ?? const <SyncScopeBlock>[])
        if (block.members.any(
          (member) => member.isOwn && member.role == 'owner',
        ))
          (
            tick: exchange.span.begin,
            listId: block.scopeId,
            userName: exchange.userName,
          ),
    for (final operation in book.membershipOperations)
      if (operation.kind == MembershipOperationKind.acceptOwnershipOffer &&
          operation.isApplied)
        (
          tick: operation.span.end,
          listId: operation.scopeId!,
          userName: operation.userName,
        ),
  ]..sort((first, second) => first.tick.compareTo(second.tick));
  for (final exchange in book.exchanges) {
    for (final RecordedResult(:command) in _newlyAppliedIn(exchange)) {
      final owner = owners
          .where(
            (entry) =>
                entry.listId == command.scopeId &&
                entry.tick < exchange.span.begin,
          )
          .lastOrNull
          ?.userName;
      if (owner != null &&
          owner != exchange.userName &&
          history
              .possibleDuring(owner, exchange.span)
              .every((access) => !access.mayWrite)) {
        yield AccountAccessEffect.memberChangeWhileOwnerMayNotWrite;
      }
    }
  }
}

List<RecordedResult> _resultsOf(SyncExchange exchange) =>
    exchange.response?.results ?? const [];

/// Without the repetitions, which repeat an earlier decision.
Iterable<RecordedResult> _newlyAppliedIn(SyncExchange exchange) =>
    _resultsOf(exchange).where(
      (result) =>
          result.status == SyncResultStatus.applied && !result.isRepetition,
    );

extension on AccountAccessHistory {
  bool lacksAllDuring(String userName, EventSpan span) =>
      possibleDuring(userName, span).every(
        (access) =>
            !access.mayWrite &&
            !access.mayShare &&
            !access.mayTakeOverOwnership,
      );
}
