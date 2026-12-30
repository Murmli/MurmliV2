import '../../recording/sync_book.dart';

/// Nothing of an account comes back after its deletion, neither in a request
/// nor in an answer of any user, except for what it left in the lists of
/// others. A device of another user may still ask for a list that is gone and
/// learn of its end.
class FormerAccountRule {
  /// By the user, only those of the current account.
  final _mentions = <String, Set<_Mention>>{};
  final _formerIds = <String>{};

  /// Has to run once [check] saw every exchange of the ended account. The
  /// [keptMemberIds] are those of all entries in the lists that still exist, by
  /// the list.
  void noteAccountEnd(
    String userName, {
    required Map<String, Set<String>> keptMemberIds,
  }) {
    for (final (:scopeId, :id, :kind)
        in _mentions.remove(userName) ?? const <_Mention>{}) {
      final memberIds = keptMemberIds[scopeId];
      if (memberIds == null ||
          kind == _MentionKind.ownEntry && !memberIds.contains(id)) {
        _formerIds.add(id);
      }
    }
  }

  List<String> check(SyncExchange exchange) {
    final SyncExchange(:deviceName, :userName) = exchange;
    final known = _mentions.putIfAbsent(userName, () => {});
    final knownScopeIds = {for (final mention in known) mention.scopeId};
    final failures = <String>[];
    for (final mention in _mentionsIn(exchange)) {
      final (:scopeId, :id, :kind) = mention;
      if (!_formerIds.contains(id) ||
          kind == _MentionKind.farewell && knownScopeIds.contains(scopeId)) {
        known.add(mention);
      } else {
        failures.add(
          'former account: $deviceName: the exchange names $id of a deleted '
          'account',
        );
      }
    }
    return failures;
  }
}

typedef _Mention = ({String scopeId, String id, _MentionKind kind});

enum _MentionKind {
  /// In a command or as a removed scope.
  farewell,
  state,
  ownEntry,
}

Set<_Mention> _mentionsIn(SyncExchange exchange) {
  _Mention mention(String scopeId, String id, _MentionKind kind) =>
      (scopeId: scopeId, id: id, kind: kind);
  return {
    for (final command in exchange.commands)
      for (final id in [command.scopeId, command.recordId])
        mention(command.scopeId, id, _MentionKind.farewell),
    if (exchange.response case final response?) ...{
      for (final block in response.scopes) ...{
        for (final id in [
          block.scopeId,
          for (final record in block.records) record.id,
          for (final record in block.deletedRecords) record.id,
        ])
          mention(block.scopeId, id, _MentionKind.state),
        for (final member in block.members)
          mention(
            block.scopeId,
            member.memberId,
            member.isOwn ? _MentionKind.ownEntry : _MentionKind.state,
          ),
      },
      for (final scope in response.removedScopes)
        mention(scope.scopeId, scope.scopeId, _MentionKind.farewell),
      for (final scopeId in response.tokenState.scopeVersions.keys)
        mention(scopeId, scopeId, _MentionKind.state),
    },
  };
}
