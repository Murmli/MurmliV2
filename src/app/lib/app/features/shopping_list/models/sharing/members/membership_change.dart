import 'package:dart_mappable/dart_mappable.dart';

part 'membership_change.mapper.dart';

/// What ends memberships in a shared list.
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
