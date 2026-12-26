import '../../recording/sync_book.dart';

/// The database keeps its identity until the server goes back to a snapshot.
/// Then it gets a new one, and a token of the old one brings the full state of
/// everything.
class IdentityRule {
  int? _identityHash;
  int? _formerIdentityHash;

  /// The devices that got an answer since the restore, null without one.
  Set<String>? _answeredDevices;

  /// Has to run after [check] saw every earlier exchange, while no request is
  /// open.
  void noteServerRestore() {
    _formerIdentityHash = _identityHash;
    _identityHash = null;
    _answeredDevices = {};
  }

  /// Has to see the answered exchanges of each device in their order.
  List<String> check(SyncExchange exchange, RecordedResponse response) {
    final SyncExchange(:deviceName, :hasToken, :isReceived) = exchange;
    final identityHash = response.tokenState.databaseIdentityHash;
    final isFirstSinceRestore =
        isReceived && (_answeredDevices?.add(deviceName) ?? false);
    return [
      if (identityHash == _formerIdentityHash)
        'identity: $deviceName: the database kept its identity although the '
            'server went back to a snapshot'
      else if (identityHash != (_identityHash ??= identityHash))
        'identity: $deviceName: the identity of the database changed',
      if (isFirstSinceRestore &&
          hasToken &&
          !(response.coversAllScopes &&
              response.scopes.every((block) => block.fullState)))
        'identity: $deviceName: the first answer since the restore lacks the '
            'full state of all scopes',
    ];
  }
}
