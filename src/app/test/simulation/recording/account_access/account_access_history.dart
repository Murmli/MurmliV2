import '../order/event_span.dart';

/// What an account may do.
typedef AccountAccess = ({
  bool mayWrite,
  bool mayShare,
  bool mayTakeOverOwnership,
});

/// The rights of an account the simulation environment was never told about.
const AccountAccess fullAccountAccess = (
  mayWrite: true,
  mayShare: true,
  mayTakeOverOwnership: true,
);

/// The rights each account had during a run. No restore of the server takes them
/// back.
class AccountAccessHistory {
  final _changesByUserName =
      <String, List<({AccountAccess access, EventSpan span})>>{};

  /// The [span] begins before the change is requested and ends after its answer.
  /// The changes of one account have to follow one another.
  void noteChange(
    String userName,
    AccountAccess access, {
    required EventSpan span,
  }) => _changesByUserName.putIfAbsent(userName, () => []).add((
    access: access,
    span: span,
  ));

  /// The rights the server can have found while it worked on a request, the
  /// oldest first.
  Set<AccountAccess> possibleDuring(String userName, EventSpan span) {
    final changes = _changesByUserName[userName] ?? const [];
    return {
      changes
              .where((change) => change.span.endedBefore(span))
              .lastOrNull
              ?.access ??
          fullAccountAccess,
      for (final change in changes)
        if (change.span.overlaps(span)) change.access,
    };
  }

  AccountAccess latestOf(String userName) =>
      _changesByUserName[userName]?.last.access ?? fullAccountAccess;

  /// Has to run once every earlier request of the user was judged. The next
  /// account of the user may do everything.
  void endAccount(String userName) => _changesByUserName.remove(userName);
}
