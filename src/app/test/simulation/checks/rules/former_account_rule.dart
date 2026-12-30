import '../../recording/sync_book.dart';

/// Nothing of an account comes back after its deletion, neither in a request
/// nor in an answer of any user.
class FormerAccountRule {
  final _formerIds = <String>{};

  /// Expects every exchange of the ended account.
  void noteAccountEnd(Iterable<SyncExchange> exchanges) =>
      _formerIds.addAll(exchanges.expand(_idsIn));

  List<String> check(SyncExchange exchange) => [
    for (final id in _idsIn(exchange).where(_formerIds.contains))
      'former account: ${exchange.deviceName}: the exchange names $id of a '
          'deleted account',
  ];
}

Set<String> _idsIn(SyncExchange exchange) => {
  for (final command in exchange.commands) ...[
    command.scopeId,
    command.recordId,
  ],
  if (exchange.response case final response?) ...[
    for (final block in response.scopes) ...[
      block.scopeId,
      for (final record in block.records) record.id,
      for (final record in block.deletedRecords) record.id,
      for (final member in block.members) member.memberId,
    ],
    for (final scope in response.removedScopes) scope.scopeId,
    ...response.tokenState.scopeVersions.keys,
  ],
};
