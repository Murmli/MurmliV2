import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../dialogs/shopping_list_dialogs.dart';
import '../sharing/invitation_scan_sheet.dart';
import 'current_list_follow_up.dart';
import 'shopping_list_switcher_sheet.dart';

Future<void> openShoppingListSwitcher(BuildContext context, WidgetRef ref) =>
    runSheetFollowUp(
      context,
      showAppBottomSheet<AsyncCallback>(
        context,
        builder: (_, close) => ShoppingListSwitcherSheet(
          close: close,
          createList: () => openCreateShoppingListDialog(context, ref),
          joinList: () => openInvitationScanSheet(context),
        ),
      ),
    );
