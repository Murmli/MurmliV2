import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/sync/status/waiting_change_count_provider.dart';
import '../../../credits/widgets/open_credits_button.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sync_status/sync_status.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../views/sync_status/sync_status_line.dart';
import 'sync_status_sheet.dart';

class ShoppingListStatusLine extends ConsumerWidget {
  const ShoppingListStatusLine({required this.shownStatus, super.key});

  final SyncStatus shownStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:checkedCount, :totalCount) = ref.watch(
      shoppingListScreenStateProvider.select(
        (state) => switch (state) {
          ShoppingListScreenOpened(
            :final checkedItemCount,
            :final totalItemCount,
          ) =>
            (checkedCount: checkedItemCount, totalCount: totalItemCount),
          _ => (checkedCount: 0, totalCount: 0),
        },
      ),
    );
    return SyncStatusLine(
      status: shownStatus,
      waitingChangeCount: ref.watch(waitingChangeCountProvider).value ?? 0,
      checkedCount: checkedCount,
      totalCount: totalCount,
      onTap: () =>
          unawaited(openSyncStatusSheet(context, shownStatus: shownStatus)),
      trailing: const OpenCreditsButton(),
    );
  }
}
