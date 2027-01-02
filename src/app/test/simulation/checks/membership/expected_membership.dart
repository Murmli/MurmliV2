import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../expected_rows.dart';
import 'expected_member.dart';
import 'sharing_effect.dart';

const _maxValidInvitationsPerScope = 10;
const _owner = 'owner';
const _member = 'member';
const _memberNotFound = 'member-not-found';

enum ScopeAccess {
  missingScope,
  none,
  member,

  /// Also in the own personal scope.
  owner,
}

/// How a user lost the access to a scope.
enum ScopeLoss {
  /// The user deleted the scope or left it.
  byOwnAccount,

  /// Its owner deleted it, ended the membership or deleted the own account.
  byAnotherAccount,

  /// The server went back to a state in which the user was not in it.
  byRestore,
}

/// Whether an item of a list names a user.
enum EntryReference {
  none,

  /// The order in which the server processed the changes is unknown.
  possible,
  certain,
}

/// What a device can have found at the end of an operation on a list.
typedef SharingView = ({
  ScopeAccess? access,

  /// What the invitation of a join demands.
  String? joinRejection,
  bool Function(String invitationId) isInvitationOpen,
});

typedef _Decision = ({String? rejection, bool isKnownToDevice});

ScopeLoss _lossByDeletion(String userName, {required String deletedBy}) =>
    userName == deletedBy ? ScopeLoss.byOwnAccount : ScopeLoss.byAnotherAccount;

/// Who is in which shared list, who owns it and which invitations are open, as
/// the rules of sharing demand it after the operations of all users. The limits
/// for the members of a list and for the lists of a user are missing, because
/// the users of a run never reach them.
class ExpectedMembership {
  /// [referenceTo] tells whether an item of the scope names the user when the
  /// server processes the operation, or without one while no request is open.
  ExpectedMembership({
    required this._referenceTo,
    required this._onSharingEffect,
  });

  final EntryReference Function(
    String scopeId,
    String userName,
    MembershipOperation? operation,
  )
  _referenceTo;
  final void Function(SharingEffect effect) _onSharingEffect;

  final _membersByScope = <String, List<ExpectedMember>>{};
  final _invitations = <String, _ExpectedInvitation>{};
  final _displayNames = <String, String>{};

  final _losses = <({String userName, String scopeId}), ScopeLoss>{};

  final _decidedOperations =
      <({String userName, String operationId}), _Decision>{};

  final _memberIdsOfEndedAccounts = <String>{};
  var _endedAccountCount = 0;

  /// The entries that went with the end of a membership. Whoever joins again
  /// gets a new one.
  final _droppedEntries = <({String scopeId, MemberEntry entry})>{};

  ExpectedMembership copy() => ExpectedMembership(
    referenceTo: _referenceTo,
    onSharingEffect: _onSharingEffect,
  )..addCopyOf(this);

  void addCopyOf(ExpectedMembership other) {
    _membersByScope.addAll({
      for (final MapEntry(key: scopeId, value: members)
          in other._membersByScope.entries)
        scopeId: [for (final member in members) member.copy()],
    });
    _invitations.addAll({
      for (final MapEntry(key: invitationId, value: invitation)
          in other._invitations.entries)
        invitationId: invitation.copy(),
    });
    _displayNames.addAll(other._displayNames);
    _losses.addAll(other._losses);
    _decidedOperations.addAll(other._decidedOperations);
    _memberIdsOfEndedAccounts.addAll(other._memberIdsOfEndedAccounts);
    _endedAccountCount = other._endedAccountCount;
    _droppedEntries.addAll(other._droppedEntries);
  }

  /// Has to run on a copy of the state the server went back to. The devices
  /// still know the lists their users had in the [discarded] state.
  void noteRestore({required ExpectedMembership discarded}) {
    final formerAccesses = {
      ...discarded._losses.keys,
      for (final MapEntry(key: scopeId, value: members)
          in discarded._membersByScope.entries)
        for (final member in members)
          if (member.isActive) (userName: member.userName, scopeId: scopeId),
    };
    for (final access in formerAccesses) {
      final (:userName, :scopeId) = access;
      final hadAccess = discarded._activeMember(scopeId, userName) != null;
      if (_activeMember(scopeId, userName) == null) {
        _losses.putIfAbsent(access, () => ScopeLoss.byRestore);
        if (hadAccess && _membersByScope.containsKey(scopeId)) {
          _onSharingEffect(SharingEffect.joinUndoneByRestore);
        }
      } else if (discarded._losses[access] == ScopeLoss.byAnotherAccount &&
          discarded._membersByScope.containsKey(scopeId)) {
        _onSharingEffect(SharingEffect.removalUndoneByRestore);
      }
    }
    for (final scopeId in _membersByScope.keys) {
      if (discarded._membersByScope.containsKey(scopeId) &&
          discarded.ownerNameOf(scopeId) != ownerNameOf(scopeId)) {
        _onSharingEffect(SharingEffect.transferUndoneByRestore);
      }
    }
  }

  /// The cleanup after a clock jump forgets the ids of the operations and
  /// removes every former member whom no item names any more. The invitations
  /// stay, because the server keeps them for a day after they expired, which no
  /// run reaches.
  void noteClockJump() {
    _decidedOperations.clear();
    for (final MapEntry(key: scopeId, value: members)
        in _membersByScope.entries) {
      for (final member in members) {
        if (member.isActive) {
          continue;
        }
        switch (_referenceTo(scopeId, member.userName, null)) {
          case EntryReference.none:
            member.former = FormerEntry(member.entry, isKept: false);
          case EntryReference.possible:
            _reopenFormerEntryOf(member);
          case EntryReference.certain:
            break;
        }
      }
    }
  }

  /// The profile and the own entry of a user carry the same name, so the first
  /// answer that names one of them tells it.
  void learnDisplayName(String userName, String name) {
    if (_displayNames.containsKey(userName)) {
      return;
    }
    _displayNames[userName] = name;
    for (final member in _membersByScope.values.expand((members) => members)) {
      if (member.userName == userName) {
        member.name ??= name;
      }
    }
  }

  void learnOwnName(SyncScopeBlock block, {required String viewer}) {
    for (final member in block.members) {
      if (member.isOwn) {
        learnDisplayName(viewer, member.name);
      }
    }
  }

  /// Null while no answer has named the user.
  String? displayNameOf(String userName) => _displayNames[userName];

  void addScope(String scopeId, {required String ownerName}) {
    _membersByScope[scopeId] = [
      ExpectedMember(ownerName, role: _owner, name: _displayNames[ownerName]),
    ];
    _losses.remove((userName: ownerName, scopeId: scopeId));
  }

  void removeScope(String scopeId, {required String deletedBy}) {
    _takeScope(scopeId, deletedBy: deletedBy);
    if (_losses.entries.any(
      (loss) =>
          loss.key.scopeId == scopeId &&
          loss.key.userName != deletedBy &&
          loss.value == ScopeLoss.byOwnAccount,
    )) {
      _onSharingEffect(SharingEffect.deletionAfterLeaving);
    }
  }

  /// Ends the lists the user owns. The entries in other lists that an item
  /// still names belong to the returned name from now on, so that the next
  /// account of the user gets new ones.
  String endAccount(String userName) {
    final formerName = 'deleted account ${++_endedAccountCount} of $userName';
    for (final scopeId in [..._membersByScope.keys]) {
      final member = _memberOf(scopeId, userName);
      if (member == null) {
        continue;
      }
      _countAccountEnd(scopeId, member);
      if (member.isActive && member.role == _owner) {
        _takeScope(scopeId, deletedBy: userName);
        continue;
      }
      _end(member, scopeId: scopeId, loss: ScopeLoss.byOwnAccount);
      member.userName = formerName;
      if (member.entry.memberId case final memberId?) {
        _memberIdsOfEndedAccounts.add(memberId);
      }
    }
    _displayNames.remove(userName);
    _losses.removeWhere((lost, _) => lost.userName == userName);
    _decidedOperations.removeWhere(
      (operation, _) => operation.userName == userName,
    );
    return formerName;
  }

  void _countAccountEnd(String scopeId, ExpectedMember member) {
    final others = _membersByScope[scopeId]!.where(
      (other) => other != member && other.isActive,
    );
    if (member.isActive && member.role == _owner) {
      if (others.isNotEmpty) {
        _onSharingEffect(SharingEffect.ownerAccountDeleted);
      }
      if (others.any((other) => other.isOwnershipOffered)) {
        _onSharingEffect(SharingEffect.ownerAccountDeletedWithOpenOffer);
      }
      return;
    }
    if (member.isActive) {
      _onSharingEffect(SharingEffect.memberAccountDeleted);
    }
    if (member.hasHandedOver) {
      _onSharingEffect(SharingEffect.formerOwnerAccountDeleted);
    }
  }

  void _takeScope(String scopeId, {required String deletedBy}) {
    _invitations.removeWhere((_, invitation) => invitation.scopeId == scopeId);
    for (final member in _membersByScope.remove(scopeId)!) {
      if (member.isActive) {
        _losses[(userName: member.userName, scopeId: scopeId)] =
            _lossByDeletion(member.userName, deletedBy: deletedBy);
      }
    }
  }

  ScopeAccess accessOf(String userName, String scopeId) {
    if (!_membersByScope.containsKey(scopeId)) {
      return ScopeAccess.missingScope;
    }
    return switch (_activeMember(scopeId, userName)?.role) {
      null => ScopeAccess.none,
      _owner => ScopeAccess.owner,
      _ => ScopeAccess.member,
    };
  }

  String ownerNameOf(String scopeId) => _membersByScope[scopeId]!
      .singleWhere((member) => member.role == _owner && member.isActive)
      .userName;

  bool hasScope(String scopeId) => _membersByScope.containsKey(scopeId);

  Set<String> scopeIdsOf(String userName) => {
    for (final scopeId in _membersByScope.keys)
      if (_activeMember(scopeId, userName) != null) scopeId,
  };

  /// Null for a scope the user sees or never saw.
  ScopeLoss? lossOf(String userName, String scopeId) =>
      _losses[(userName: userName, scopeId: scopeId)];

  /// Like [lossOf], but once [deletedBy] has also deleted the scope.
  ScopeLoss? lossAfterDeletion(
    String userName,
    String scopeId, {
    required String deletedBy,
  }) => _activeMember(scopeId, userName) == null
      ? lossOf(userName, scopeId)
      : _lossByDeletion(userName, deletedBy: deletedBy);

  Map<String, Set<String>> get memberIdsByScope => {
    for (final MapEntry(key: scopeId, value: members)
        in _membersByScope.entries)
      scopeId: {for (final member in members) ?member.entry.memberId},
  };

  String? memberIdOf(String userName, {required String scopeId}) =>
      _memberOf(scopeId, userName)?.entry.memberId;

  /// Includes the former members. The own entry is missing until an answer
  /// names it.
  void addMembersTo(
    DeviceSnapshot snapshot,
    String scopeId, {
    required String viewer,
  }) {
    final rows = _rowsOf(
      _membersByScope[scopeId]!.where(
        (member) =>
            (member.entry.memberId != null || member.userName != viewer) &&
            member.former?.isKept != false,
      ),
      scopeId: scopeId,
      viewer: viewer,
      idOf: (member) => member.entry.memberId,
    );
    for (final MapEntry(key: memberId, value: row) in rows.entries) {
      snapshot[$SyncMembersTable.$name]!['$scopeId/$memberId'] = row;
    }
  }

  /// Compares the members an answer to [viewer] names with those of this state.
  MembersReading readMembers(
    SyncScopeBlock block, {
    required String viewer,
    required String deviceName,
  }) {
    final scopeId = block.scopeId;
    final members = _membersByScope[scopeId]!;
    final endedIds = {
      ..._memberIdsOfEndedAccounts,
      for (final dropped in _droppedEntries)
        if (dropped.scopeId == scopeId) ?dropped.entry.memberId,
    };
    final ids = <MemberEntry, String>{};
    for (final answered in block.members) {
      if (members.any((member) => member.entry.memberId == answered.memberId) ||
          endedIds.contains(answered.memberId)) {
        continue;
      }
      final entry = members
          .where(
            (member) =>
                member.entry.memberId == null &&
                member.entry.mayHave(answered.memberId) &&
                !ids.containsKey(member.entry) &&
                (answered.isOwn
                    ? member.userName == viewer
                    : member.userName != viewer &&
                          member.hasName(answered.name)),
          )
          .firstOrNull
          ?.entry;
      if (entry != null) {
        ids[entry] = answered.memberId;
      }
    }
    String? idOf(ExpectedMember member) =>
        member.entry.memberId ?? ids[member.entry];
    final answeredById = {
      for (final answered in block.members) answered.memberId: answered,
    };
    final keptEntries = {
      for (final member in members)
        if (member.former case final former? when former.isKept == null)
          former: answeredById.containsKey(idOf(member)),
    };
    final differences = describeDifferences(
      firstName: 'the expected state',
      first: {
        'members': _rowsOf(
          members.where(
            (member) =>
                (keptEntries[member.former] ?? member.former?.isKept) != false,
          ),
          scopeId: scopeId,
          viewer: viewer,
          idOf: idOf,
          answeredById: answeredById,
        ),
      },
      secondName: 'the response to $deviceName',
      second: {
        'members': {
          for (final MapEntry(key: memberId, value: answered)
              in answeredById.entries)
            memberId: memberRowOf(answered, scopeId: scopeId),
        },
      },
    );
    return MembersReading(
      problems: [
        if (differences.isNotEmpty) ...[
          'The members of $scopeId are wrong:',
          ...differences,
        ],
      ],
      ids: ids,
      keptEntries: keptEntries,
    );
  }

  /// Fails unless the server decided as the rules demand it, and otherwise
  /// carries the operation out. With [isScopeMissing] it came before the
  /// creation or after the deletion of its scope. The server found the
  /// [accountAccess] of the user.
  void apply(
    MembershipOperation operation, {
    required AccountAccess accountAccess,
    bool isScopeMissing = false,
  }) {
    final MembershipOperation(
      :deviceName,
      :userName,
      :kind,
      :operationId,
      :rejection,
    ) = operation;
    final key = operationId == null
        ? null
        : (userName: userName, operationId: operationId);
    final decision = _decidedOperations[key];
    if (key != null) {
      _decidedOperations[key] = (
        rejection: rejection,
        isKnownToDevice:
            operation.isReceived || (decision?.isKnownToDevice ?? false),
      );
    }
    final demanded = decision == null
        ? rejectionOf(
            operation,
            accountAccess: accountAccess,
            isScopeMissing: isScopeMissing,
          )
        : decision.rejection;
    if (rejection != demanded) {
      fail(
        'operations: $deviceName: the server '
        '${rejection == null ? 'applied' : 'rejected'} '
        '${decision == null ? '' : 'the repeated '}${kind.name} in the scope '
        '${operation.scopeId}${rejection == null ? '' : ' with $rejection'} '
        'instead of ${demanded == null ? 'applying it' : 'rejecting it with '
                  '$demanded'}',
      );
    }
    if (decision != null) {
      if (!decision.isKnownToDevice) {
        _onSharingEffect(SharingEffect.repetitionAfterLostAnswer);
      }
      return;
    }
    if (rejection == null || rejection == _memberNotFound) {
      _rejoinedTargetOf(operation)?.entry.former!.isKept = rejection == null;
    }
    if (rejection == null) {
      _carryOut(operation);
    }
  }

  /// With [isListMissing] the list does not exist yet or no longer.
  SharingView viewOf(
    String userName, {
    required String? listId,
    required String? joinInvitationId,
    required int serverTime,
    bool isListMissing = false,
  }) => (
    access: listId == null
        ? null
        : isListMissing
        ? ScopeAccess.missingScope
        : accessOf(userName, listId),
    joinRejection: joinInvitationId == null
        ? null
        : isListMissing
        ? 'invitation-not-found'
        : _rejectionOfJoin(
            userName,
            invitationId: joinInvitationId,
            serverTime: serverTime,
          ),
    isInvitationOpen: (invitationId) =>
        !isListMissing &&
        (_invitations[invitationId]?.isOpenAt(serverTime) ?? false),
  );

  /// The problem a join of the user ends with, null if it succeeds. The preview
  /// of the invitation ends with the same.
  String? _rejectionOfJoin(
    String userName, {
    required String invitationId,
    required int serverTime,
  }) {
    final invitation = _invitations[invitationId];
    if (invitation == null) {
      return 'invitation-not-found';
    }
    if (_activeMember(invitation.scopeId, userName) != null) {
      return null;
    }
    return invitation.isEnded
        ? 'invitation-not-found'
        : invitation.expiresAt <= serverTime
        ? 'invitation-expired'
        : null;
  }

  /// Whether the operation repeats one the server has decided about.
  bool isRepetition(MembershipOperation operation) =>
      operation.operationId != null &&
      _decidedOperations.containsKey((
        userName: operation.userName,
        operationId: operation.operationId!,
      ));

  /// The problem a new operation has to end with, null if it succeeds. The
  /// server decides whether a member who joined again still has the former id.
  String? rejectionOf(
    MembershipOperation operation, {
    required AccountAccess accountAccess,
    required bool isScopeMissing,
  }) {
    final MembershipOperation(
      :kind,
      :userName,
      :memberId,
      :invitationId,
      :serverTime,
      :isApplied,
    ) = operation;
    if (kind == MembershipOperationKind.changeDisplayName) {
      return null;
    }
    if (kind == MembershipOperationKind.join) {
      if (isScopeMissing) {
        return 'invitation-not-found';
      }
      return _rejectionOfJoin(
        userName,
        invitationId: invitationId!,
        serverTime: serverTime,
      );
    }
    final scopeId = operation.scopeId!;
    final own = _activeMember(scopeId, userName);
    if (own == null || isScopeMissing) {
      return 'scope-not-found';
    }
    final isOwner = own.role == _owner;
    switch (kind) {
      case MembershipOperationKind.leave:
        return isOwner ? 'owner-cannot-leave' : null;
      case MembershipOperationKind.acceptOwnershipOffer:
        return !own.isOwnershipOffered
            ? 'ownership-offer-not-found'
            : !accountAccess.mayTakeOverOwnership
            ? 'account-may-not-take-over-ownership'
            : null;
      case MembershipOperationKind.declineOwnershipOffer:
        return null;
      case MembershipOperationKind.createInvitation:
      case MembershipOperationKind.revokeInvitation:
      case MembershipOperationKind.removeMember:
      case MembershipOperationKind.endSharing:
      case MembershipOperationKind.offerOwnership:
      case MembershipOperationKind.withdrawOwnershipOffer:
        if (!isOwner) {
          return 'not-scope-owner';
        }
      case MembershipOperationKind.changeDisplayName:
      case MembershipOperationKind.join:
        break;
    }
    return switch (kind) {
      MembershipOperationKind.createInvitation when !accountAccess.mayShare =>
        'account-may-not-share',
      MembershipOperationKind.createInvitation
          when _validInvitationCount(scopeId, serverTime) >=
              _maxValidInvitationsPerScope =>
        'invitation-limit-reached',
      MembershipOperationKind.removeMember ||
      MembershipOperationKind.offerOwnership
          when _otherActiveMember(scopeId, memberId!) == null &&
              !(isApplied && _rejoinedTargetOf(operation) != null) =>
        _memberNotFound,
      _ => null,
    };
  }

  void _carryOut(MembershipOperation operation) {
    final MembershipOperation(:kind, :userName, :memberId, :invitationId) =
        operation;
    if (kind == MembershipOperationKind.changeDisplayName) {
      startRename(operation);
      for (final member in _activeEntriesOf(userName)) {
        member.replacedName = null;
      }
      return;
    }
    final scopeId = operation.scopeId!;
    final members = _membersByScope[scopeId]!;
    switch (kind) {
      case MembershipOperationKind.createInvitation:
        _invitations[invitationId!] = _ExpectedInvitation(
          scopeId: scopeId,
          expiresAt: operation.expiresAt!,
        );
      case MembershipOperationKind.revokeInvitation:
        if (_invitations[invitationId] case final invitation?
            when invitation.scopeId == scopeId) {
          invitation.isEnded = true;
        }
      case MembershipOperationKind.join:
        _join(scopeId, userName);
      case MembershipOperationKind.removeMember:
        _end(
          _otherActiveMember(scopeId, memberId!)!,
          operation: operation,
          scopeId: scopeId,
          loss: ScopeLoss.byAnotherAccount,
        );
        _endInvitations(scopeId);
      case MembershipOperationKind.leave:
        _end(
          _activeMember(scopeId, userName)!,
          operation: operation,
          scopeId: scopeId,
          loss: ScopeLoss.byOwnAccount,
        );
      case MembershipOperationKind.endSharing:
        for (final member in [...members]) {
          if (member.isActive && member.role != _owner) {
            _end(
              member,
              operation: operation,
              scopeId: scopeId,
              loss: ScopeLoss.byAnotherAccount,
            );
          }
        }
        _endInvitations(scopeId);
      case MembershipOperationKind.offerOwnership:
        final recipient = _otherActiveMember(scopeId, memberId!);
        for (final member in members) {
          member.isOwnershipOffered = member == recipient;
        }
      case MembershipOperationKind.withdrawOwnershipOffer:
        for (final member in members) {
          member.isOwnershipOffered = false;
        }
      case MembershipOperationKind.declineOwnershipOffer:
        _activeMember(scopeId, userName)!.isOwnershipOffered = false;
      case MembershipOperationKind.acceptOwnershipOffer:
        for (final member in members) {
          member
            ..hasHandedOver |= member.role == _owner
            ..role = member.userName == userName ? _owner : _member;
        }
        _activeMember(scopeId, userName)!.isOwnershipOffered = false;
        _endInvitations(scopeId);
        _onSharingEffect(SharingEffect.acceptedOffer);
      case MembershipOperationKind.changeDisplayName:
        break;
    }
  }

  /// The state in which the profile has the new name, but each list may still
  /// have the old one. [apply] ends it.
  void startRename(MembershipOperation operation) {
    final MembershipOperation(:userName, displayName: name!) = operation;
    _displayNames[userName] = name;
    for (final member in _activeEntriesOf(userName)) {
      member
        ..replacedName = member.name
        ..name = name;
    }
  }

  Iterable<ExpectedMember> _activeEntriesOf(String userName) => _membersByScope
      .values
      .expand((members) => members)
      .where((member) => member.userName == userName && member.isActive);

  void _join(String scopeId, String userName) {
    if (_activeMember(scopeId, userName) != null) {
      return;
    }
    switch (_losses.remove((userName: userName, scopeId: scopeId))) {
      case ScopeLoss.byOwnAccount:
        _onSharingEffect(SharingEffect.rejoinAfterLeaving);
      case ScopeLoss.byAnotherAccount:
        _onSharingEffect(SharingEffect.rejoinAfterRemoval);
      case ScopeLoss.byRestore || null:
        break;
    }
    final name = _displayNames[userName];
    if (_memberOf(scopeId, userName) case final member?) {
      if (member.former!.isKept != true) {
        member.entry = MemberEntry(former: member.former);
      }
      member
        ..former = null
        ..name = name;
    } else {
      _membersByScope[scopeId]!.add(
        ExpectedMember(userName, role: _member, name: name),
      );
    }
  }

  void _end(
    ExpectedMember member, {
    MembershipOperation? operation,
    required String scopeId,
    required ScopeLoss loss,
  }) {
    member.isOwnershipOffered = false;
    switch (_referenceTo(scopeId, member.userName, operation)) {
      case EntryReference.none:
        _membersByScope[scopeId]!.remove(member);
        _droppedEntries.add((scopeId: scopeId, entry: member.entry));
      case EntryReference.possible:
        _reopenFormerEntryOf(member);
      case EntryReference.certain:
        member.former = FormerEntry(member.entry, isKept: true);
    }
    _losses[(userName: member.userName, scopeId: scopeId)] = loss;
  }

  /// Only the server knows whether the entry stays, unless it is already gone.
  void _reopenFormerEntryOf(ExpectedMember member) {
    if (member.former?.isKept != false) {
      member.former = FormerEntry(member.entry, isKept: null);
    }
  }

  void _endInvitations(String scopeId) {
    for (final invitation in _invitations.values) {
      if (invitation.scopeId == scopeId) {
        invitation.isEnded = true;
      }
    }
  }

  int _validInvitationCount(String scopeId, int serverTime) => _invitations
      .values
      .where(
        (invitation) =>
            invitation.scopeId == scopeId && invitation.isOpenAt(serverTime),
      )
      .length;

  ExpectedMember? _memberOf(String scopeId, String userName) =>
      _membersByScope[scopeId]
          ?.where((member) => member.userName == userName)
          .firstOrNull;

  ExpectedMember? _activeMember(String scopeId, String userName) {
    final member = _memberOf(scopeId, userName);
    return member != null && member.isActive ? member : null;
  }

  ExpectedMember? _otherActiveMember(String scopeId, String memberId) =>
      _membersByScope[scopeId]!
          .where(
            (member) =>
                member.entry.memberId == memberId &&
                member.isActive &&
                member.role != _owner,
          )
          .firstOrNull;

  /// The member who left and joined again, if nothing has told yet whether the
  /// id the [operation] names is still theirs.
  ExpectedMember? _rejoinedTargetOf(MembershipOperation operation) =>
      _membersByScope[operation.scopeId]
          ?.where(
            (member) =>
                member.isActive &&
                member.role != _owner &&
                member.entry.mayHaveKept(operation.memberId),
          )
          .firstOrNull;

  Map<String, Map<String, Object?>> _rowsOf(
    Iterable<ExpectedMember> members, {
    required String scopeId,
    required String viewer,
    required String? Function(ExpectedMember member) idOf,
    Map<String, SyncMemberEntry> answeredById = const {},
  }) => {
    for (final member in members)
      idOf(member) ?? 'unknown id of ${member.name}': memberRowOf(
        SyncMemberEntry(
          memberId: idOf(member) ?? '',
          name: switch (answeredById[idOf(member)]?.name) {
            final answered? when member.hasName(answered) => answered,
            _ => member.name ?? '',
          },
          role: member.role,
          state: member.isActive
              ? SyncMemberState.active
              : SyncMemberState.former,
          isOwn: member.userName == viewer,
          ownershipOffered:
              member.isOwnershipOffered &&
              (member.userName == viewer || ownerNameOf(scopeId) == viewer),
        ),
        scopeId: scopeId,
      ),
  };
}

class _ExpectedInvitation {
  _ExpectedInvitation({required this.scopeId, required this.expiresAt});

  final String scopeId;
  final int expiresAt;

  /// An expired invitation has not ended.
  var isEnded = false;

  bool isOpenAt(int serverTime) => !isEnded && expiresAt > serverTime;

  _ExpectedInvitation copy() =>
      _ExpectedInvitation(scopeId: scopeId, expiresAt: expiresAt)
        ..isEnded = isEnded;
}
