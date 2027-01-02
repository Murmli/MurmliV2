import 'package:dart_mappable/dart_mappable.dart';

part 'membership_change_state.mapper.dart';

@MappableEnum()
enum MembershipChangeFailureReason {
  /// Nothing was requested, because the list could not be synced.
  notSynced,
  rateLimited,

  /// The server may have carried out the change.
  unanswered,
  failed,
}

@MappableEnum()
enum MembershipChangeEnd {
  /// The account has left, but the list is still on the device.
  leftBeforeSync,
  memberAlreadyGone,
  notOwner,
  ownerCannotLeave,
  offerGone,
  mayNotTakeOver,

  /// The account that wants to accept already owns too many lists.
  tooManyOwnLists,

  /// The owner is in too many lists of others to become a member of this one.
  tooManySharedLists,
}

@MappableClass()
sealed class MembershipChangeState with MembershipChangeStateMappable {
  const MembershipChangeState();
}

@MappableClass()
final class MembershipChangeAsking extends MembershipChangeState
    with MembershipChangeAskingMappable {
  const MembershipChangeAsking({this.failure, this.retryAfter});

  /// Why the previous attempt did not work out.
  final MembershipChangeFailureReason? failure;
  final Duration? retryAfter;
}

/// The list is being synced. Nothing has been requested yet, so the person
/// can still turn back.
@MappableClass()
final class MembershipChangeSyncing extends MembershipChangeState
    with MembershipChangeSyncingMappable {
  const MembershipChangeSyncing();
}

@MappableClass()
final class MembershipChangeRequesting extends MembershipChangeState
    with MembershipChangeRequestingMappable {
  const MembershipChangeRequesting();
}

@MappableClass()
final class MembershipChangeDone extends MembershipChangeState
    with MembershipChangeDoneMappable {
  const MembershipChangeDone();
}

/// The account may not do it, and its status tells why.
@MappableClass()
final class MembershipChangeRestricted extends MembershipChangeState
    with MembershipChangeRestrictedMappable {
  const MembershipChangeRestricted();
}

/// Trying again makes no sense, and the person has to know why.
@MappableClass()
final class MembershipChangeEnded extends MembershipChangeState
    with MembershipChangeEndedMappable {
  const MembershipChangeEnded(this.end);

  final MembershipChangeEnd end;
}
