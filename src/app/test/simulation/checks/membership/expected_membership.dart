import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../recording/membership/membership_operation.dart';
import '../expected_rows.dart';
import 'sharing_effect.dart';

const _maxValidInvitationsPerScope = 10;
const _owner = 'owner';
const _member = 'member';

/// What a user may do in a scope of the server.
enum ScopeAccess {
  missingScope,
  none,
  member,

  /// Also in the own personal scope.
  owner,
}

typedef _Decision = ({String? rejection, bool isKnownToDevice});

/// Who is in which shared list, who owns it and which invitations are open, as
/// the rules of sharing demand it after the operations of all users. The limits
/// for the members of a list and for the lists of a user are missing, because
/// the users of a run never reach them.
class ExpectedMembership {
  /// [isReferenced] tells whether an item of the scope names the user.
  ExpectedMembership({
    required this._isReferenced,
    required this._onSharingEffect,
  });

  final bool Function(String scopeId, String userName) _isReferenced;
  final void Function(SharingEffect effect) _onSharingEffect;

  final _membersByScope = <String, List<_ExpectedMember>>{};
  final _invitations = <String, _ExpectedInvitation>{};
  final _displayNames = <String, String>{};

  /// How each user lost the scopes they no longer see.
  final _losses =
      <({String userName, String scopeId}), ({bool isByOwnAccount})>{};

  final _decidedOperations =
      <({String userName, String operationId}), _Decision>{};

  /// Later changes to one of the two leave the other as it is.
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
  }

  /// The profile and the own entry of a user carry the same name, so the first
  /// answer that names one of them tells it.
  void learnDisplayName(String userName, String name) =>
      _displayNames.putIfAbsent(userName, () => name);

  void addScope(String scopeId, {required String ownerName}) {
    _membersByScope[scopeId] = [
      _ExpectedMember(ownerName, role: _owner, name: _displayNames[ownerName]),
    ];
    _losses.remove((userName: ownerName, scopeId: scopeId));
  }

  void removeScope(String scopeId, {required String deletedBy}) {
    for (final member in _takeScope(scopeId)) {
      if (member.isActive) {
        _losses[(userName: member.userName, scopeId: scopeId)] = (
          isByOwnAccount: member.userName == deletedBy,
        );
      }
    }
    if (_losses.entries.any(
      (loss) =>
          loss.key.scopeId == scopeId &&
          loss.key.userName != deletedBy &&
          loss.value.isByOwnAccount,
    )) {
      _onSharingEffect(SharingEffect.deletionAfterLeaving);
    }
  }

  /// Expects a user whose lists nobody else is in.
  void endAccount(String userName) {
    [
      for (final scopeId in _membersByScope.keys)
        if (_memberOf(scopeId, userName) != null) scopeId,
    ].forEach(_takeScope);
    _displayNames.remove(userName);
    _losses.removeWhere((lost, _) => lost.userName == userName);
  }

  List<_ExpectedMember> _takeScope(String scopeId) {
    _invitations.removeWhere((_, invitation) => invitation.scopeId == scopeId);
    return _membersByScope.remove(scopeId)!;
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

  /// Null for a scope the user sees or never saw.
  ({bool isByOwnAccount})? lossOf(String userName, String scopeId) =>
      _losses[(userName: userName, scopeId: scopeId)];

  /// Null until an answer names the member.
  String? memberIdOf(String userName, {required String scopeId}) =>
      _memberOf(scopeId, userName)?.memberId;

  /// Includes the former members. The own entry is missing until an answer
  /// names it.
  Map<String, Map<String, Object?>> memberRows(
    String scopeId, {
    required String viewer,
  }) => {
    for (final member in _membersByScope[scopeId]!)
      if (member.memberId != null || member.userName != viewer)
        member.memberId ?? 'unknown id of ${member.name}': _rowOf(
          member,
          scopeId: scopeId,
          viewer: viewer,
        ),
  };

  /// Learns the ids an answer to [viewer] names and expects everything else as
  /// it has to be.
  void readMembers(
    SyncScopeBlock block, {
    required String viewer,
    required String deviceName,
  }) {
    final scopeId = block.scopeId;
    final members = _membersByScope[scopeId]!;
    for (final answered in block.members) {
      if (answered.isOwn) {
        learnDisplayName(viewer, answered.name);
      }
      if (members.any((member) => member.memberId == answered.memberId)) {
        continue;
      }
      members
              .where(
                (member) =>
                    (member.memberId == null || member.mayHaveNewId) &&
                    (answered.isOwn
                        ? member.userName == viewer
                        : member.userName != viewer &&
                              member.name == answered.name),
              )
              .firstOrNull
              ?.memberId =
          answered.memberId;
    }
    final answeredRows = {
      for (final member in block.members)
        member.memberId: memberRowOf(member, scopeId: scopeId),
    };
    for (final member in members) {
      member.name ??= _displayNames[member.userName];
      if (answeredRows.containsKey(member.memberId)) {
        member.mayHaveNewId = false;
      }
    }
    // Once nothing references a former member, the cleanup of the server may
    // have removed the entry.
    members.removeWhere(
      (member) =>
          !member.isActive &&
          !answeredRows.containsKey(member.memberId) &&
          !_isReferenced(scopeId, member.userName),
    );
    final differences = describeDifferences(
      firstName: 'the expected state',
      first: {
        'members': {
          for (final member in members)
            member.memberId ?? 'unknown id of ${member.name}': _rowOf(
              member,
              scopeId: scopeId,
              viewer: viewer,
            ),
        },
      },
      secondName: 'the response to $deviceName',
      second: {'members': answeredRows},
    );
    if (differences.isNotEmpty) {
      fail(['The members of $scopeId are wrong:', ...differences].join('\n'));
    }
  }

  /// Fails unless the server decided as the rules demand it, and otherwise
  /// carries the operation out.
  void apply(MembershipOperation operation) {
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
        ? _rejectionOf(operation)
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
    if (rejection == null) {
      _carryOut(operation);
    }
  }

  /// The problem a join of the user ends with, null if it succeeds. The preview
  /// of the invitation ends with the same.
  String? rejectionOfJoin(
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

  String? _rejectionOf(MembershipOperation operation) {
    final MembershipOperation(
      :kind,
      :userName,
      :memberId,
      :invitationId,
      :serverTime,
    ) = operation;
    if (kind == MembershipOperationKind.changeDisplayName) {
      return null;
    }
    if (kind == MembershipOperationKind.join) {
      return rejectionOfJoin(
        userName,
        invitationId: invitationId!,
        serverTime: serverTime,
      );
    }
    final scopeId = operation.scopeId!;
    final own = _activeMember(scopeId, userName);
    if (own == null) {
      return 'scope-not-found';
    }
    final isOwner = own.role == _owner;
    switch (kind) {
      case MembershipOperationKind.leave:
        return isOwner ? 'owner-cannot-leave' : null;
      case MembershipOperationKind.acceptOwnershipOffer:
        return own.isOwnershipOffered ? null : 'ownership-offer-not-found';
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
      MembershipOperationKind.createInvitation
          when _validInvitationCount(scopeId, serverTime) >=
              _maxValidInvitationsPerScope =>
        'invitation-limit-reached',
      MembershipOperationKind.removeMember ||
      MembershipOperationKind.offerOwnership
          when _otherActiveMember(scopeId, memberId!) == null =>
        'member-not-found',
      _ => null,
    };
  }

  void _carryOut(MembershipOperation operation) {
    final MembershipOperation(:kind, :userName, :memberId, :invitationId) =
        operation;
    if (kind == MembershipOperationKind.changeDisplayName) {
      _rename(userName, operation.displayName!);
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
          scopeId: scopeId,
          isByOwnAccount: false,
        );
        _endInvitations(scopeId);
      case MembershipOperationKind.leave:
        _end(
          _activeMember(scopeId, userName)!,
          scopeId: scopeId,
          isByOwnAccount: true,
        );
      case MembershipOperationKind.endSharing:
        for (final member in [...members]) {
          if (member.isActive && member.role != _owner) {
            _end(member, scopeId: scopeId, isByOwnAccount: false);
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
          member.role = member.userName == userName ? _owner : _member;
        }
        _activeMember(scopeId, userName)!.isOwnershipOffered = false;
        _endInvitations(scopeId);
        _onSharingEffect(SharingEffect.acceptedOffer);
      case MembershipOperationKind.changeDisplayName:
        break;
    }
  }

  void _rename(String userName, String name) {
    _displayNames[userName] = name;
    for (final members in _membersByScope.values) {
      for (final member in members) {
        if (member.userName == userName && member.isActive) {
          member.name = name;
        }
      }
    }
  }

  void _join(String scopeId, String userName) {
    if (_activeMember(scopeId, userName) != null) {
      return;
    }
    if (_losses.remove((userName: userName, scopeId: scopeId))
        case (:final isByOwnAccount)?) {
      _onSharingEffect(
        isByOwnAccount
            ? SharingEffect.rejoinAfterLeaving
            : SharingEffect.rejoinAfterRemoval,
      );
    }
    final name = _displayNames[userName];
    if (_memberOf(scopeId, userName) case final former?) {
      former
        ..isActive = true
        ..name = name
        ..mayHaveNewId = !_isReferenced(scopeId, userName);
    } else {
      _membersByScope[scopeId]!.add(
        _ExpectedMember(userName, role: _member, name: name),
      );
    }
  }

  void _end(
    _ExpectedMember member, {
    required String scopeId,
    required bool isByOwnAccount,
  }) {
    member
      ..isActive = false
      ..isOwnershipOffered = false;
    if (!_isReferenced(scopeId, member.userName)) {
      _membersByScope[scopeId]!.remove(member);
    }
    _losses[(userName: member.userName, scopeId: scopeId)] = (
      isByOwnAccount: isByOwnAccount,
    );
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
            invitation.scopeId == scopeId &&
            !invitation.isEnded &&
            invitation.expiresAt > serverTime,
      )
      .length;

  _ExpectedMember? _memberOf(String scopeId, String userName) =>
      _membersByScope[scopeId]
          ?.where((member) => member.userName == userName)
          .firstOrNull;

  _ExpectedMember? _activeMember(String scopeId, String userName) {
    final member = _memberOf(scopeId, userName);
    return member != null && member.isActive ? member : null;
  }

  _ExpectedMember? _otherActiveMember(String scopeId, String memberId) =>
      _membersByScope[scopeId]!
          .where(
            (member) =>
                member.memberId == memberId &&
                member.isActive &&
                member.role != _owner,
          )
          .firstOrNull;

  Map<String, Object?> _rowOf(
    _ExpectedMember member, {
    required String scopeId,
    required String viewer,
  }) => memberRowOf(
    SyncMemberEntry(
      memberId: member.memberId ?? '',
      name: member.name ?? '',
      role: member.role,
      state: member.isActive ? SyncMemberState.active : SyncMemberState.former,
      isOwn: member.userName == viewer,
      ownershipOffered:
          member.isOwnershipOffered &&
          (member.userName == viewer || ownerNameOf(scopeId) == viewer),
    ),
    scopeId: scopeId,
  );
}

class _ExpectedMember {
  _ExpectedMember(this.userName, {required this.role, required this.name});

  final String userName;
  String role;

  /// Null while no answer has named the user.
  String? name;

  /// Null until an answer names the member.
  String? memberId;
  var isActive = true;
  var isOwnershipOffered = false;

  /// After a rejoin with an entry that the cleanup of the server may have
  /// removed before.
  var mayHaveNewId = false;

  _ExpectedMember copy() => _ExpectedMember(userName, role: role, name: name)
    ..memberId = memberId
    ..isActive = isActive
    ..isOwnershipOffered = isOwnershipOffered
    ..mayHaveNewId = mayHaveNewId;
}

class _ExpectedInvitation {
  _ExpectedInvitation({required this.scopeId, required this.expiresAt});

  final String scopeId;
  final int expiresAt;

  /// An expired invitation has not ended.
  var isEnded = false;

  _ExpectedInvitation copy() =>
      _ExpectedInvitation(scopeId: scopeId, expiresAt: expiresAt)
        ..isEnded = isEnded;
}
