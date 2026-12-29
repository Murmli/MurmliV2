import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/members_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _members(List<ShoppingListMember> members, {bool canChange = true}) =>
    SheetPreview(
      builder: (_, _) => MembersView(
        members: members,
        canChange: canChange,
        onInvite: () {},
        onChange: (_) {},
        onDeleteList: () {},
      ),
    );

@widgetbook.UseCase(
  name: 'Owner',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget ownerMembersView(BuildContext context) => _members(
  sampleMembers(
    context.knobs.int.slider(
      label: 'Members',
      initialValue: 3,
      min: 2,
      max: maxSampleMemberCount,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Member',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget memberMembersView(BuildContext context) =>
    _members(sampleMembers(3, isOwner: false));

@widgetbook.UseCase(
  name: 'Owner with an open offer',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget offeringOwnerMembersView(BuildContext context) =>
    _members(sampleMembers(3, isOwnershipOffered: true));

@widgetbook.UseCase(
  name: 'Member with an offer',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget offeredMemberMembersView(BuildContext context) =>
    _members(sampleMembers(3, isOwner: false, isOwnershipOffered: true));

@widgetbook.UseCase(
  name: 'Offline',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget offlineMembersView(BuildContext context) =>
    _members(sampleMembers(3), canChange: false);

@widgetbook.UseCase(
  name: 'Nobody else left',
  type: MembersView,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget aloneMembersView(BuildContext context) => _members(sampleMembers(1));
