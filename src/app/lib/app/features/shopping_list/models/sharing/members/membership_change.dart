import 'package:dart_mappable/dart_mappable.dart';

part 'membership_change.mapper.dart';

/// What changes who is in a shared list or who owns it.
@MappableClass()
sealed class MembershipChange with MembershipChangeMappable {
  const MembershipChange();
}

@MappableClass()
final class LeaveList extends MembershipChange with LeaveListMappable {
  const LeaveList();
}

@MappableClass()
final class EndSharing extends MembershipChange with EndSharingMappable {
  const EndSharing();
}

@MappableClass()
final class RemoveMember extends MembershipChange with RemoveMemberMappable {
  const RemoveMember({required this.memberId, required this.name});

  final String memberId;

  /// May be empty, as in the entry of the member.
  final String name;
}

@MappableClass()
final class OfferOwnership extends MembershipChange
    with OfferOwnershipMappable {
  const OfferOwnership({required this.memberId, required this.name});

  final String memberId;

  /// May be empty, as in the entry of the member.
  final String name;
}

@MappableClass()
final class WithdrawOwnershipOffer extends MembershipChange
    with WithdrawOwnershipOfferMappable {
  const WithdrawOwnershipOffer();
}

@MappableClass()
final class AcceptOwnershipOffer extends MembershipChange
    with AcceptOwnershipOfferMappable {
  const AcceptOwnershipOffer();
}

@MappableClass()
final class DeclineOwnershipOffer extends MembershipChange
    with DeclineOwnershipOfferMappable {
  const DeclineOwnershipOffer();
}
