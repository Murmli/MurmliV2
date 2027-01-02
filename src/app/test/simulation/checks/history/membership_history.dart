import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../device/device_snapshot.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import '../../recording/token_state.dart';
import '../expected_rows.dart';
import '../expected_state.dart';
import '../membership/expected_member.dart';
import '../membership/expected_membership.dart';
import '../rules/decision_rules.dart';
import '../rules/notice_rule.dart';
import 'commit_range.dart';
import 'scope_change.dart';
import 'sharing_overlap.dart';

/// What the server decided and answered in one exchange, explained by one order
/// in which it can have processed the requests, and what no order explains.
typedef ExplainedAnswer = ({AnswerAccess access, List<String> problems});

typedef _State = ({
  ExpectedMembership membership,

  /// When the operation before the state was committed, null for the first.
  CommitRange? start,

  /// The whole request of that operation.
  EventSpan? operation,
});

typedef _NamedStatus = ({
  Map<String, Object?> fields,
  int databaseIdentityHash,
  ScopeVersion? scopeVersion,
});

/// Every state of the membership since no request was open the last time.
///
/// The operations of a run never overlap one another, so their order is known,
/// and with it the states between them. The requests of the devices do overlap
/// them. Such an exchange can have met every state from the last operation that
/// ended before it began to the last one that began before it ended: its window.
/// As the server reads an answer from one snapshot, a single state of the window
/// has to explain all of it. The commands come before that snapshot, in their
/// order. Only a change of the display name is no single moment, because the
/// server renames the profile first and then the entry in each list on its own.
/// A state of its own allows both names there.
///
/// The creation and the deletion of a list are commands, so their place among
/// the operations is open too. Everything that shows whether the list existed
/// narrows it. No window outlives [settle].
class MembershipHistory {
  MembershipHistory(
    ExpectedMembership membership, {
    required this._onSharingOverlap,
  }) : _states = [_firstState(membership)];

  final void Function(SharingOverlap overlap) _onSharingOverlap;
  List<_State> _states;
  final _creations = <String, ScopeChange>{};
  final _deletions = <String, ScopeChange>{};

  final _personalScopeIdsByUserName = <String, String>{};
  final _nameConfirmationsByUserName = <String, bool>{};
  final _statusesByUserName = <String, _NamedStatus>{};

  final _usersWithFirstList = <String>{};

  static _State _firstState(ExpectedMembership membership) =>
      (membership: membership, start: null, operation: null);

  ExpectedMembership get _latest => _states.last.membership;

  /// Has to see all [answered] exchanges since [settle], in the order in which
  /// they ended, before anything else does. Reports the scopes nobody created.
  List<String> addScopes(List<(SyncExchange, RecordedResponse)> answered) {
    for (final (exchange, response) in answered) {
      for (final RecordedResult(
            command: SyncRequestCommand(:scopeId),
            :isRepetition,
            :isAppliedListCreation,
          )
          in response.results) {
        if (isAppliedListCreation &&
            !isRepetition &&
            !_latest.hasScope(scopeId)) {
          _latest.addScope(scopeId, ownerName: exchange.userName);
          _creations[scopeId] = ScopeChange(
            userName: exchange.userName,
            span: exchange.span,
          );
        }
      }
    }
    for (final (exchange, response) in answered) {
      for (final result in response.results) {
        final scopeId = result.command.scopeId;
        if (result.isAppliedListDeletion &&
            !result.isRepetition &&
            _latest.hasScope(scopeId)) {
          _deletions[scopeId] = ScopeChange(
            userName: exchange.userName,
            span: exchange.span,
          );
        }
      }
    }
    return [
      for (final (exchange, response) in answered)
        for (final block in response.scopes)
          if (!_addNamedScope(
            block,
            userName: exchange.userName,
            tokenState: response.tokenState,
          ))
            'access: the response to ${exchange.deviceName} names the unknown '
                'scope ${block.scopeId} (${block.kind})',
    ];
  }

  /// The server creates only the personal scope with the profile and the first
  /// list of each account by itself.
  bool _addNamedScope(
    SyncScopeBlock block, {
    required String userName,
    required TokenState tokenState,
  }) {
    final scopeId = block.scopeId;
    if (block.kind == personalKind) {
      for (final record in block.records) {
        if (record.dataType == accountProfile) {
          final fields = record.fields! as Map<String, Object?>;
          _nameConfirmationsByUserName.putIfAbsent(
            userName,
            () => fields['displayNameConfirmed']! as bool,
          );
          _latest.learnDisplayName(userName, fields['displayName']! as String);
        } else if (record.dataType == accountStatus) {
          _learnStatus(userName, (
            fields: record.fields! as Map<String, Object?>,
            databaseIdentityHash: tokenState.databaseIdentityHash,
            scopeVersion: tokenState.scopeVersions[scopeId],
          ));
        }
      }
      return _personalScopeIdsByUserName.putIfAbsent(userName, () => scopeId) ==
          scopeId;
    }
    _latest.learnOwnName(block, viewer: userName);
    if (_latest.hasScope(scopeId)) {
      return true;
    }
    if (!isFirstList(block) || !_usersWithFirstList.add(userName)) {
      return false;
    }
    _latest.addScope(scopeId, ownerName: userName);
    return true;
  }

  /// Of overlapping requests, the one the server processed first can end last,
  /// so only the version of the scope tells which status is newer.
  void _learnStatus(String userName, _NamedStatus status) {
    if (_statusesByUserName[userName]
        case (
          fields: _,
          :final databaseIdentityHash,
          scopeVersion: (:final epoch, :final version),
        )
        when databaseIdentityHash == status.databaseIdentityHash) {
      if (status.scopeVersion case final named?
          when named.epoch == epoch && named.version < version) {
        return;
      }
    }
    _statusesByUserName[userName] = status;
  }

  /// Has to see every operation in its order, each before the answers that
  /// ended after it began. Fails unless the server decided as the rules demand
  /// it in one of the possible orders.
  void apply(MembershipOperation operation) {
    final MembershipOperation(:scopeId, :rejection, :span, :kind) = operation;
    final membership = _latest;
    final range = CommitRange(span);
    var isScopeMissing = false;
    if (scopeId != null && !membership.isRepetition(operation)) {
      final presences = _presencesOf(
        scopeId,
        span: span,
        lastBefore: _states.length - 1,
        firstAfter: _states.length,
      );
      final fitting = {
        for (final presence in presences)
          if (membership.rejectionOf(
                operation,
                isScopeMissing: presence != ScopePresence.present,
              ) ==
              rejection)
            presence,
      };
      isScopeMissing = !(fitting.isEmpty ? presences : fitting).contains(
        ScopePresence.present,
      );
      if (fitting.length == 1) {
        _narrow(
          scopeId,
          fitting.single,
          lastBefore: _states.length - 1,
          firstAfter: _states.length,
          before: (change) => change.range.mustPrecedeCommit(range),
          after: (change) => range.mustPrecedeCommit(change.range),
        );
      }
    }
    final isRename = kind == MembershipOperationKind.changeDisplayName;
    if (isRename) {
      _states.add((
        membership: membership.copy()..startRename(operation),
        start: CommitRange(span),
        operation: span,
      ));
    }
    _states.add((
      membership: membership.copy()
        ..apply(operation, isScopeMissing: isScopeMissing),
      start: range,
      operation: span,
    ));
    if (isRename) {
      _nameConfirmationsByUserName[operation.userName] = true;
    }
  }

  /// Has to see the answered exchanges in the order in which they ended. The
  /// device knew the [knownScopeIds] when it sent the request.
  ExplainedAnswer explain(
    SyncExchange exchange,
    RecordedResponse response, {
    required Set<String> knownScopeIds,
  }) {
    final window = _windowOf(exchange.span);
    var earliest = window.first;
    final beforeResults = <ScopeAccess>[];
    for (final (index, result) in response.results.indexed) {
      final precedingResults = response.results.sublist(0, index);
      final followingResults = response.results.sublist(index);
      final options = [
        for (final state in window)
          if (state >= earliest)
            for (final access in _accessesTo(
              result.command.scopeId,
              exchange: exchange,
              state: state,
              precedingResults: precedingResults,
              followingResults: followingResults,
            ))
              (state: state, access: access),
      ];
      final fitting = [
        for (final option in options)
          if (result.isRepetition || isAllowedWith(option.access, result))
            option,
      ];
      if (fitting.isEmpty) {
        // The decision rules report it.
        beforeResults.add(options.first.access);
        continue;
      }
      if (fitting.length < options.length) {
        _onSharingOverlap(SharingOverlap.resultByOpenOrder);
      }
      earliest = fitting.first.state;
      beforeResults.add(fitting.first.access);
    }
    final explanations = [
      for (final state in window)
        if (state >= earliest)
          _explainWith(state, exchange, response, knownScopeIds: knownScopeIds),
    ];
    final fitting = [
      for (final explanation in explanations)
        if (explanation.isComplete) explanation,
    ];
    if (fitting.isEmpty) {
      final closest = explanations.reduce(
        (first, second) =>
            second.problems.length <= first.problems.length ? second : first,
      );
      return (
        access: (beforeResults: beforeResults, losses: closest.losses),
        problems: closest.problems,
      );
    }
    _learnFrom(fitting, exchange);
    return (
      access: (beforeResults: beforeResults, losses: fitting.first.losses),
      problems: const [],
    );
  }

  /// What the device of an attempt can have found while [span] lasted, after
  /// the operations of the attempt.
  List<SharingView> viewsAfter(
    EventSpan span, {
    required String userName,
    required String? listId,
    required String? joinInvitationId,
    required int serverTime,
  }) {
    final state = _states.lastIndexWhere(
      (state) => (state.operation?.end ?? 0) < span.end,
    );
    final membership = _states[state].membership;
    return [
      for (final presence
          in listId == null
              ? {ScopePresence.present}
              : _presencesOf(
                  listId,
                  span: span,
                  lastBefore: state,
                  firstAfter: state,
                ))
        membership.viewOf(
          userName,
          listId: listId,
          joinInvitationId: joinInvitationId,
          serverTime: serverTime,
          isListMissing: presence != ScopePresence.present,
        ),
    ];
  }

  /// Leaves only the last state. Has to run once every exchange and operation
  /// was seen, while no request is open.
  List<String> settle() {
    final problems = [
      for (final (changes, name) in [
        (_creations, 'creation'),
        (_deletions, 'deletion'),
      ])
        for (final MapEntry(key: scopeId, value: change) in changes.entries)
          if (!_canHappenBetween(change, scopeId, 0, _states.length - 1))
            'access: no order of the requests allows the $name of the scope '
                '$scopeId by ${change.userName}',
    ];
    final membership = _latest;
    for (final MapEntry(key: scopeId, value: deletion) in _deletions.entries) {
      membership.removeScope(scopeId, deletedBy: deletion.userName);
    }
    _creations.clear();
    _deletions.clear();
    _states = [_firstState(membership)];
    return problems;
  }

  /// The following members expect that [settle] ran.
  void noteClockJump() => _latest.noteClockJump();

  ExpectedMembership takeSnapshot() => _latest.copy();

  void restoreTo(ExpectedMembership snapshot) =>
      _states = [_firstState(snapshot.copy()..noteRestore(discarded: _latest))];

  /// Returns the scopes that ended with the account, and the name its remaining
  /// changes and entries belong to from now on.
  ({Set<String> endedScopeIds, String formerName}) endAccount(String userName) {
    final endedScopeIds = {
      ?_personalScopeIdsByUserName.remove(userName),
      for (final scopeId in _latest.scopeIdsOf(userName))
        if (_latest.accessOf(userName, scopeId) == ScopeAccess.owner) scopeId,
    };
    final formerName = _latest.endAccount(userName);
    _nameConfirmationsByUserName.remove(userName);
    _statusesByUserName.remove(userName);
    _usersWithFirstList.remove(userName);
    return (endedScopeIds: endedScopeIds, formerName: formerName);
  }

  Map<String, Set<String>> get memberIdsByList => _latest.memberIdsByScope;

  String? memberIdOf(String userName, {required String listId}) =>
      _latest.memberIdOf(userName, scopeId: listId);

  bool isPersonalScopeOf(String userName, String scopeId) =>
      _personalScopeIdsByUserName[userName] == scopeId;

  /// The scopes of the user with their members, the profile and the status, but
  /// without any other record.
  DeviceSnapshot snapshotWithoutRecords(String userName) {
    final snapshot = emptySnapshot();
    void addScope(String scopeId, String kind) =>
        snapshot[$SyncScopesTable.$name]![scopeId] = SyncScope(
          scopeId: scopeId,
          kind: kind,
        ).toJson();
    if (_personalScopeIdsByUserName[userName] case final scopeId?) {
      addScope(scopeId, personalKind);
      if (_nameConfirmationsByUserName[userName] case final isConfirmed?) {
        snapshot[tableOf(accountProfile)]![scopeId] = rowOf(
          accountProfile,
          scopeId: scopeId,
          recordId: scopeId,
          fields: {
            'displayName': _latest.displayNameOf(userName),
            'displayNameConfirmed': isConfirmed,
          },
          createdAt: 0,
          changedAt: 0,
          changedBy: null,
        );
      }
      if (_statusesByUserName[userName] case final status?) {
        snapshot[tableOf(accountStatus)]![scopeId] = rowOf(
          accountStatus,
          scopeId: scopeId,
          recordId: scopeId,
          fields: status.fields,
          createdAt: 0,
          changedAt: 0,
          changedBy: null,
        );
      }
    }
    for (final scopeId in _latest.scopeIdsOf(userName)) {
      addScope(scopeId, shoppingList);
      _latest.addMembersTo(snapshot, scopeId, viewer: userName);
    }
    return snapshot;
  }

  List<int> _windowOf(EventSpan span) => [
    for (var state = 0; state < _states.length; state++)
      if ((_states[state].start?.canPrecede(span.end) ?? true) &&
          (_startAfter(state)?.canFollow(span.begin) ?? true))
        state,
  ];

  CommitRange? _startAfter(int state) =>
      _states.elementAtOrNull(state + 1)?.start;

  bool _canHappenBetween(
    ScopeChange change,
    String scopeId,
    int first,
    int last,
  ) {
    for (var state = first; state <= last; state++) {
      final (:membership, :start, operation: _) = _states[state];
      if (change.canHappenIn(state) &&
          (start?.canPrecedeCommit(change.range) ?? true) &&
          (_startAfter(state) == null ||
              change.range.canPrecedeCommit(_startAfter(state)!)) &&
          membership.accessOf(change.userName, scopeId) == ScopeAccess.owner) {
        return true;
      }
    }
    return false;
  }

  /// What a request of [span] can have found: the changes of the states up to
  /// [lastBefore], but none of those after [firstAfter]. For an operation
  /// [firstAfter] is the state it leads to, which does not exist yet.
  Set<ScopePresence> _presencesOf(
    String scopeId, {
    required EventSpan span,
    required int lastBefore,
    required int firstAfter,
    bool? isCreationSeen,
    bool? isDeletionSeen,
  }) {
    bool canBeSeen(ScopeChange change) =>
        change.range.canPrecede(span.end) &&
        _canHappenBetween(change, scopeId, 0, lastBefore);
    bool canBeUnseen(ScopeChange change) =>
        change.range.canFollow(span.begin) &&
        (_canHappenBetween(change, scopeId, firstAfter, _states.length - 1) ||
            // A later operation may bring the state in which it happened.
            change.canHappenFrom(_states.length) &&
                (firstAfter == _states.length ||
                    change.range.canFollow(span.end)));
    final creation = _creations[scopeId];
    final deletion = _deletions[scopeId];
    final canBeCreated =
        creation == null || (isCreationSeen ?? canBeSeen(creation));
    final canBeDeleted =
        deletion != null && (isDeletionSeen ?? canBeSeen(deletion));
    final presences = {
      if (canBeCreated &&
          (deletion == null ||
              !(isDeletionSeen ?? false) && canBeUnseen(deletion)))
        ScopePresence.present,
      if (canBeDeleted) ScopePresence.gone,
      if (creation != null &&
          !(isCreationSeen ?? false) &&
          canBeUnseen(creation))
        ScopePresence.notYet,
    };
    // Nothing explains it, so the access of the state has to show why.
    return presences.isEmpty ? {ScopePresence.present} : presences;
  }

  void _narrow(
    String scopeId,
    ScopePresence presence, {
    required int lastBefore,
    required int firstAfter,
    required void Function(ScopeChange change) before,
    required void Function(ScopeChange change) after,
  }) {
    if (_creations[scopeId] case final creation?) {
      if (presence == ScopePresence.notYet) {
        creation.mustHappenIn(first: firstAfter);
        after(creation);
      } else {
        creation.mustHappenIn(last: lastBefore);
        before(creation);
      }
    }
    if (_deletions[scopeId] case final deletion?) {
      if (presence == ScopePresence.gone) {
        deletion.mustHappenIn(last: lastBefore);
        before(deletion);
      } else {
        deletion.mustHappenIn(first: firstAfter);
        after(deletion);
      }
    }
  }

  /// The [precedingResults] of the same exchange came before, the
  /// [followingResults] after the moment in question.
  Set<ScopePresence> _presencesFor(
    String scopeId, {
    required SyncExchange exchange,
    required int state,
    required List<RecordedResult> precedingResults,
    List<RecordedResult> followingResults = const [],
  }) {
    bool? isSeen(bool Function(RecordedResult result) isChange) {
      bool names(RecordedResult result) =>
          result.command.scopeId == scopeId && isChange(result);
      return precedingResults.any(names)
          ? true
          : followingResults.any(
              (result) => names(result) && !result.isRepetition,
            )
          ? false
          : null;
    }

    return _presencesOf(
      scopeId,
      span: exchange.span,
      lastBefore: state,
      firstAfter: state,
      isCreationSeen: isSeen((result) => result.isAppliedListCreation),
      isDeletionSeen: isSeen((result) => result.isAppliedListDeletion),
    );
  }

  Set<ScopeAccess> _accessesTo(
    String scopeId, {
    required SyncExchange exchange,
    required int state,
    required List<RecordedResult> precedingResults,
    required List<RecordedResult> followingResults,
  }) {
    if (_personalScopeIdsByUserName.containsValue(scopeId)) {
      return {
        isPersonalScopeOf(exchange.userName, scopeId)
            ? ScopeAccess.owner
            : ScopeAccess.none,
      };
    }
    return {
      for (final presence in _presencesFor(
        scopeId,
        exchange: exchange,
        state: state,
        precedingResults: precedingResults,
        followingResults: followingResults,
      ))
        presence == ScopePresence.present
            ? _states[state].membership.accessOf(exchange.userName, scopeId)
            : ScopeAccess.missingScope,
    };
  }

  /// Which of the lists created or deleted since [settle] the answer shows in
  /// the [state], and for which of them it proves that.
  ({
    Map<String, ScopePresence> presences,
    Map<String, ScopePresence> provenPresences,
  })
  _readPresences(
    int state,
    SyncExchange exchange,
    RecordedResponse response, {
    required Set<String> knownScopeIds,
    required Set<String> scopeIdsOfUser,
  }) {
    final blockIds = {for (final block in response.scopes) block.scopeId};
    final removedIds = _removedIdsOf(response);
    final tokenIds = _tokenIdsOf(response);
    final showsKnown = tellsLosses(exchange, response);
    final presences = <String, ScopePresence>{};
    final provenPresences = <String, ScopePresence>{};
    for (final scopeId in {..._creations.keys, ..._deletions.keys}) {
      final possible = _presencesFor(
        scopeId,
        exchange: exchange,
        state: state,
        precedingResults: response.results,
      );
      final isShown =
          blockIds.contains(scopeId) ||
          !removedIds.contains(scopeId) &&
              (tokenIds.isEmpty
                  ? showsKnown && knownScopeIds.contains(scopeId)
                  : tokenIds.contains(scopeId));
      final fitting = possible.where(
        (presence) => (presence == ScopePresence.present) == isShown,
      );
      final presence =
          fitting.firstOrNull ?? possible.firstOrNull ?? ScopePresence.present;
      presences[scopeId] = presence;
      final isTold =
          isShown ||
          removedIds.contains(scopeId) ||
          tokenIds.isNotEmpty ||
          showsKnown && knownScopeIds.contains(scopeId);
      // A missing list may not exist yet or no longer.
      if (isTold && fitting.length <= 1 && scopeIdsOfUser.contains(scopeId)) {
        provenPresences[scopeId] = presence;
      }
    }
    return (presences: presences, provenPresences: provenPresences);
  }

  _Explanation _explainWith(
    int state,
    SyncExchange exchange,
    RecordedResponse response, {
    required Set<String> knownScopeIds,
  }) {
    final SyncExchange(:deviceName, :userName) = exchange;
    final membership = _states[state].membership;
    final scopeIdsOfUser = membership.scopeIdsOf(userName);
    final removedIds = _removedIdsOf(response);
    final tokenIds = _tokenIdsOf(response);
    final (:presences, :provenPresences) = _readPresences(
      state,
      exchange,
      response,
      knownScopeIds: knownScopeIds,
      scopeIdsOfUser: scopeIdsOfUser,
    );
    bool isPresent(String scopeId) =>
        (presences[scopeId] ?? ScopePresence.present) == ScopePresence.present;

    final visibleIds = {
      ?_personalScopeIdsByUserName[userName],
      ...scopeIdsOfUser.where(isPresent),
    };
    final readings = <MembersReading>[];
    final problems = <String>[];
    for (final block in response.scopes) {
      final scopeId = block.scopeId;
      if (!visibleIds.contains(scopeId)) {
        problems.add(
          'access: $deviceName of $userName has access to the scope $scopeId, '
          'which belongs to others or no longer exists',
        );
      } else if (block.kind == personalKind) {
        problems.addAll(_checkProfile(block, membership, exchange));
      } else {
        final reading = membership.readMembers(
          block,
          viewer: userName,
          deviceName: deviceName,
        );
        readings.add(reading);
        problems.addAll(reading.problems);
      }
    }
    problems
      ..addAll(
        checkRemovals(
          exchange,
          response,
          knownScopeIds: knownScopeIds,
          visibleScopeIds: visibleIds,
        ),
      )
      ..addAll([
        if (tokenIds.isNotEmpty)
          for (final scopeId in {
            ...tokenIds.difference(visibleIds),
            ...visibleIds.difference(tokenIds),
          })
            'access: the token of the answer to $deviceName '
                '${tokenIds.contains(scopeId) ? 'names' : 'lacks'} the scope '
                '$scopeId',
      ]);
    final losses = {
      for (final scopeId in removedIds)
        scopeId: ?switch ((_deletions[scopeId], presences[scopeId])) {
          (final deletion?, ScopePresence.gone) => membership.lossAfterDeletion(
            userName,
            scopeId,
            deletedBy: deletion.userName,
          ),
          _ => membership.lossOf(userName, scopeId),
        },
    };
    return _Explanation(
      state: state,
      problems: problems,
      losses: losses,
      explainsLosses: response.removedScopes.every(
        (scope) =>
            (losses[scope.scopeId] == ScopeLoss.byOwnAccount) ==
            scope.removedByOwnAccount,
      ),
      provenPresences: provenPresences,
      readings: readings,
    );
  }

  List<String> _checkProfile(
    SyncScopeBlock block,
    ExpectedMembership membership,
    SyncExchange exchange,
  ) {
    final expected = membership.displayNameOf(exchange.userName);
    return [
      for (final record in block.records)
        if (record.dataType == accountProfile)
          if ((record.fields! as Map<String, Object?>)['displayName']
              case final name when name != expected)
            'profile: the answer to ${exchange.deviceName} names '
                '${exchange.userName} "$name" instead of "$expected"',
    ];
  }

  /// Only what all [explanations] have in common is certain.
  void _learnFrom(List<_Explanation> explanations, SyncExchange exchange) {
    final span = exchange.span;
    final first = explanations.first.state;
    final last = explanations.last.state;
    for (final (state, (:start, membership: _, operation: _))
        in _states.indexed) {
      if (state <= first) {
        start?.mustPrecede(span.end);
      } else if (state > last) {
        start?.mustFollow(span.begin);
      }
    }
    for (final MapEntry(key: scopeId, value: presence)
        in explanations.first.provenPresences.entries) {
      if (explanations.every(
        (explanation) => explanation.provenPresences[scopeId] == presence,
      )) {
        _narrow(
          scopeId,
          presence,
          lastBefore: last,
          firstAfter: first,
          before: (change) => change.range.mustPrecede(span.end),
          after: (change) => change.range.mustFollow(span.begin),
        );
      }
    }
    for (var index = 0; index < explanations.first.readings.length; index++) {
      explanations
          .map((explanation) => explanation.readings[index])
          .reduce((shared, reading) => shared.sharedWith(reading))
          .learn();
    }
  }
}

Set<String> _removedIdsOf(RecordedResponse response) => {
  for (final scope in response.removedScopes) scope.scopeId,
};

/// The token names every scope of the user.
Set<String> _tokenIdsOf(RecordedResponse response) => {
  ...response.tokenState.scopeVersions.keys,
};

/// How one state of the window explains an answer.
class _Explanation {
  const _Explanation({
    required this.state,
    required this.problems,
    required this.losses,
    required this.explainsLosses,
    required this.provenPresences,
    required this.readings,
  });

  final int state;
  final List<String> problems;
  final Map<String, ScopeLoss> losses;

  /// The decision rules report it otherwise.
  final bool explainsLosses;

  /// Where the answer would be wrong if the list had existed or not.
  final Map<String, ScopePresence> provenPresences;
  final List<MembersReading> readings;

  bool get isComplete => problems.isEmpty && explainsLosses;
}
