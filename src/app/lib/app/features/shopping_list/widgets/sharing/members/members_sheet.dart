import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/network/network_available_provider.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../credits/models/restriction/restricted_action.dart';
import '../../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../providers/sharing/members/shopping_list_members_provider.dart';
import '../../../views/sharing/members/members_view.dart';
import '../../sheets/current_list_follow_up.dart';
import '../../sheets/shopping_list_overlays.dart';
import '../invite/invite_sheet.dart';
import 'membership_change_dialog.dart';

Future<void> openMembersSheet(
  BuildContext context,
  WidgetRef ref, {
  required String listId,
}) => runSheetFollowUp(
  context,
  showAppBottomSheet<AsyncCallback>(
    context,
    routeSettings: shoppingListOverlaySettings,
    builder: (_, close) => MembersSheet(
      listId: listId,
      onDeleteList: () => close(deleteOwnCurrentList(context, ref, listId)),
    ),
  ),
);

class MembersSheet extends ConsumerWidget {
  const MembersSheet({
    required this.listId,
    required this.onDeleteList,
    super.key,
  });

  final String listId;
  final VoidCallback onDeleteList;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MembersView(
    members: ref.watch(shoppingListMembersProvider(listId)).value ?? const [],
    canChange: ref.watch(networkAvailableProvider),
    onInvite: () => unawaited(openInviteSheet(context, listId: listId)),
    onChange: (change) {
      if (change is! AcceptOwnershipOffer ||
          ensureAccountMay(ref, RestrictedAction.takeOverOwnership)) {
        unawaited(
          openMembershipChangeDialog(
            context,
            ref,
            listId: listId,
            change: change,
          ),
        );
      }
    },
    onDeleteList: onDeleteList,
  );
}
