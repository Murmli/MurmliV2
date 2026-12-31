import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/sync/status/last_synced_at_provider.dart';
import '../../../../core/sync/status/sync_activity_provider.dart';
import '../../../../core/sync/status/waiting_change_count_provider.dart';
import '../../../../core/sync/sync_activity.dart';
import '../../../../core/sync/sync_scheduler.dart';
import '../../../../core/time/clock_provider.dart';
import '../../../../core/time/relative_time_label.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../models/sync_status/sync_status.dart';
import '../../providers/sync_status/sync_status_provider.dart';
import '../../views/sync_status/sync_status_view.dart';
import 'use_settled_sync_status.dart';

/// Has no route name on purpose: the status covers the whole app, so the sheet
/// stays open when the opened list vanishes.
Future<void> openSyncStatusSheet(
  BuildContext context, {
  required SyncStatus shownStatus,
}) => showAppBottomSheet<void>(
  context,
  builder: (_, _) => SyncStatusSheet(initiallyShownStatus: shownStatus),
);

class SyncStatusSheet extends HookConsumerWidget {
  const SyncStatusSheet({required this.initiallyShownStatus, super.key});

  /// What the status line showed when it opened the sheet.
  final SyncStatus initiallyShownStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSyncing = useState(false);
    final shownStatus = useSettledSyncStatus(
      ref.watch(currentSyncStatusProvider),
      initiallyShown: initiallyShownStatus,
    );
    final isPostponed =
        shownStatus == SyncStatus.postponed ||
        // Without a network the status stays offline during that wait.
        ref.watch(currentSyncActivityProvider) == SyncActivity.waitingForServer;

    Future<void> syncNow() async {
      isSyncing.value = true;
      try {
        await ref.read(syncSchedulerProvider).syncNow();
      } finally {
        if (context.mounted) {
          isSyncing.value = false;
        }
      }
    }

    return SyncStatusView(
      status: shownStatus,
      // A number would contradict a status that still shows as synced.
      waitingChangeCount: shownStatus == SyncStatus.synced
          ? 0
          : ref.watch(waitingChangeCountProvider).value ?? 0,
      lastSyncedAtLabel: switch (ref.watch(lastSyncedAtProvider).value) {
        null => null,
        final lastSyncedAt => relativeTimeLabel(
          context.t,
          lastSyncedAt,
          now: ref.watch(appClockProvider).now(),
        ),
      },
      isSyncing: isSyncing.value,
      onSyncNow: isPostponed ? null : () => unawaited(syncNow()),
    );
  }
}
