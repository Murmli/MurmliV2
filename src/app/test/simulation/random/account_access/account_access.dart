import '../../environment/accounts/simulated_user.dart';
import '../../environment/simulation_environment.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import '../random_step.dart';
import 'random_account_access.dart';

/// The rights an account got. A new account of a user starts with all of them,
/// without a change.
typedef RecordedAccountAccess = ({
  String userName,
  AccountAccess access,
  EventSpan span,
  bool isNewAccount,
});

/// Changes the rights of the current accounts of a run. No two changes may run
/// at the same time, and the server has to know the account.
class AccountAccessChanges {
  AccountAccessChanges({
    required this._environment,
    required this._book,
    required this._protocol,
  });

  final SimulationEnvironment _environment;
  final SyncBook _book;
  final List<String> _protocol;

  /// Unlike the book, also keeps what ended accounts had.
  final recorded = <RecordedAccountAccess>[];

  /// The [origin] starts the line of the protocol.
  Future<void> take(
    RandomAccountAccess drawn, {
    required List<SimulatedUser> users,
    required String origin,
  }) async {
    final user = pickTarget(drawn.user, users);
    final access = pickAccountAccess(
      drawn,
      current: _book.accountAccess.latestOf(user.name),
    );
    if (access != null) {
      await _change(user, access, origin: origin);
    }
  }

  /// Gives only the right to write back if the account of the [user] lacks it.
  /// The [origin] starts the line of the protocol.
  Future<void> allowWriting(
    SimulatedUser user, {
    required String origin,
  }) async {
    final (:mayWrite, :mayShare, :mayTakeOverOwnership) = _book.accountAccess
        .latestOf(user.name);
    if (!mayWrite) {
      await _change(user, (
        mayWrite: true,
        mayShare: mayShare,
        mayTakeOverOwnership: mayTakeOverOwnership,
      ), origin: origin);
    }
  }

  /// Has to run once the account before was deleted.
  void noteNewAccount(SimulatedUser user) => recorded.add((
    userName: user.name,
    access: fullAccountAccess,
    span: EventSpan(_book.takeTick(), _book.takeTick()),
    isNewAccount: true,
  ));

  Future<void> _change(
    SimulatedUser user,
    AccountAccess access, {
    required String origin,
  }) async {
    final line = _protocol.length;
    _protocol.add('$origin, rights of ${user.name}: ${_describe(access)}');
    final begin = _book.takeTick();
    await _environment.setAccountAccess(user.subject, access);
    final span = EventSpan(begin, _book.takeTick());
    _protocol[line] += ', set';
    _book.accountAccess.noteChange(user.name, access, span: span);
    recorded.add((
      userName: user.name,
      access: access,
      span: span,
      isNewAccount: false,
    ));
  }
}

String _describe(AccountAccess access) {
  final missing = [
    if (!access.mayWrite) 'mayWrite',
    if (!access.mayShare) 'mayShare',
    if (!access.mayTakeOverOwnership) 'mayTakeOverOwnership',
  ];
  return missing.isEmpty ? 'all' : 'without ${missing.join(', ')}';
}
