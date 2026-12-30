import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/icon_tile.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/sync_status/sync_status.dart';
import 'last_synced_label.dart';
import 'sync_status_appearance.dart';
import 'sync_status_text.dart';

const _progressIndicatorSize = 24.0;

class SyncStatusView extends StatelessWidget {
  const SyncStatusView({
    required this.status,
    required this.waitingChangeCount,
    required this.lastSyncedAt,
    required this.now,
    required this.isSyncing,
    required this.onSyncNow,
    super.key,
  });

  final SyncStatus status;
  final int waitingChangeCount;

  /// `null` before the first sync.
  final DateTime? lastSyncedAt;
  final DateTime now;
  final bool isSyncing;

  /// `null` while the server asked the app to wait.
  final VoidCallback? onSyncNow;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.syncStatus;
    final (:title, :hint) = syncStatusText(context.t, status);
    return BottomSheetFrame(
      title: translations.title,
      actions: FilledButton(
        onPressed: isSyncing ? null : onSyncNow,
        child: isSyncing
            ? SizedBox.square(
                dimension: _progressIndicatorSize,
                child: CircularProgressIndicator(
                  semanticsLabel: translations.inProgress,
                ),
              )
            : Text(translations.syncNow),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: ListEntry(
                variant: ListEntryVariant.menuWithFullSubtitle,
                leading: IconTile(
                  icon: status.symbol,
                  tone: status.needsAttention
                      ? IconTileTone.brand
                      : IconTileTone.neutral,
                ),
                title: title,
                subtitle: hint,
              ),
            ),
          ),
          const Divider(),
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.cloud_upload_rounded,
            title: translations.waitingChanges,
            subtitle: waitingChangeCount == 0
                ? translations.noWaitingChanges
                : '$waitingChangeCount',
          ),
          const Divider(),
          ListEntry(
            variant: ListEntryVariant.menuWithFullSubtitle,
            icon: Symbols.history_rounded,
            title: translations.lastSynced.title,
            subtitle: lastSyncedLabel(
              context.t,
              lastSyncedAt: lastSyncedAt,
              now: now,
            ),
          ),
        ],
      ),
    );
  }
}
