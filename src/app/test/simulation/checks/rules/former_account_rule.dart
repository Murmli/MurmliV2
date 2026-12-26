import '../../recording/sync_book.dart';

/// Nothing of an account comes back after its deletion, neither in a request
/// nor in an answer.
class FormerAccountRule {
  /// Expects every exchange of the accounts before.
  FormerAccountRule(Iterable<SyncExchange> formerExchanges)
    : _formerIds = formerExchanges.expand(_idsIn).toSet();

  final Set<String> _formerIds;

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
