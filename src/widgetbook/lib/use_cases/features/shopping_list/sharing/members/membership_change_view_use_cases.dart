import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/membership_change_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _removeMember = RemoveMember(memberId: 'sample-member-0', name: 'Anna');

Widget _change(MembershipChange change, MembershipChangeState state) =>
    SingleChildScrollView(
      child: MembershipChangeView(
        change: change,
        state: state,
        onConfirm: () {},
        onClose: () {},
      ),
    );

@widgetbook.UseCase(
  name: 'Leave',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget leaveMembershipChangeView(BuildContext context) =>
    _change(const LeaveList(), const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'Remove member',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget removeMembershipChangeView(BuildContext context) =>
    _change(_removeMember, const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'End sharing',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget endSharingMembershipChangeView(BuildContext context) =>
    _change(const EndSharing(), const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'Offer ownership',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget offerOwnershipMembershipChangeView(BuildContext context) => _change(
  const OfferOwnership(memberId: 'sample-member-0', name: 'Anna'),
  const MembershipChangeAsking(),
);

@widgetbook.UseCase(
  name: 'Withdraw ownership offer',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget withdrawOfferMembershipChangeView(BuildContext context) =>
    _change(const WithdrawOwnershipOffer(), const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'Accept ownership offer',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget acceptOfferMembershipChangeView(BuildContext context) =>
    _change(const AcceptOwnershipOffer(), const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'Decline ownership offer',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget declineOfferMembershipChangeView(BuildContext context) =>
    _change(const DeclineOwnershipOffer(), const MembershipChangeAsking());

@widgetbook.UseCase(
  name: 'Syncing',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget syncingMembershipChangeView(BuildContext context) =>
    _change(const LeaveList(), const MembershipChangeSyncing());

@widgetbook.UseCase(
  name: 'Requesting',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget requestingMembershipChangeView(BuildContext context) =>
    _change(const LeaveList(), const MembershipChangeRequesting());

@widgetbook.UseCase(
  name: 'Failed',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget failedMembershipChangeView(BuildContext context) => _change(
  const LeaveList(),
  MembershipChangeAsking(
    failure: context.knobs.object.dropdown(
      label: 'Failure',
      options: MembershipChangeFailureReason.values,
      labelBuilder: (reason) => reason?.name ?? '',
    ),
    retryAfter: const Duration(seconds: 30),
  ),
);

@widgetbook.UseCase(
  name: 'Ended',
  type: MembershipChangeView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget endedMembershipChangeView(BuildContext context) => _change(
  _removeMember,
  MembershipChangeEnded(
    context.knobs.object.dropdown(
      label: 'End',
      options: MembershipChangeEnd.values,
      labelBuilder: (end) => end.name,
    ),
  ),
);
