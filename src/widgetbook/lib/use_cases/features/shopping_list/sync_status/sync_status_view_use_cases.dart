import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

final _lastSyncedAt = DateTime(2026, 12, 24, 14, 5);

String _today(Translations translations) =>
    translations.relativeTime.today(time: _lastSyncedAt);

Widget _sheet(
  SyncStatus status, {
  int waitingChangeCount = 0,
  String Function(Translations translations) lastSyncedAtLabel = _today,
  bool isSyncing = false,
  bool canSyncNow = true,
}) => SheetPreview(
  builder: (context, _) => SyncStatusView(
    status: status,
    waitingChangeCount: waitingChangeCount,
    lastSyncedAtLabel: lastSyncedAtLabel(context.t),
    isSyncing: isSyncing,
    onSyncNow: canSyncNow ? () {} : null,
  ),
);

@widgetbook.UseCase(
  name: 'Synced',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget syncedSyncStatusView(BuildContext context) => _sheet(SyncStatus.synced);

@widgetbook.UseCase(
  name: 'Syncing',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget syncingSyncStatusView(BuildContext context) =>
    _sheet(SyncStatus.syncing, isSyncing: true);

@widgetbook.UseCase(
  name: 'Waiting',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget waitingSyncStatusView(BuildContext context) =>
    _sheet(SyncStatus.waiting, waitingChangeCount: 2);

@widgetbook.UseCase(
  name: 'Offline',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget offlineSyncStatusView(BuildContext context) => _sheet(
  SyncStatus.offline,
  waitingChangeCount: 2,
  lastSyncedAtLabel: (translations) =>
      translations.relativeTime.yesterday(time: _lastSyncedAt),
);

@widgetbook.UseCase(
  name: 'Failing',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget failingSyncStatusView(BuildContext context) => _sheet(
  SyncStatus.failing,
  waitingChangeCount: 2,
  lastSyncedAtLabel: (translations) => translations.relativeTime.otherDay(
    date: _lastSyncedAt,
    time: _lastSyncedAt,
  ),
);

@widgetbook.UseCase(
  name: 'Postponed',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget postponedSyncStatusView(BuildContext context) =>
    _sheet(SyncStatus.postponed, waitingChangeCount: 2, canSyncNow: false);

@widgetbook.UseCase(
  name: 'Before the first sync',
  type: SyncStatusView,
  path: '[Features]/Shopping list/Sync status',
)
Widget beforeTheFirstSyncSyncStatusView(BuildContext context) => SheetPreview(
  builder: (_, _) => SyncStatusView(
    status: SyncStatus.offline,
    waitingChangeCount: 2,
    lastSyncedAtLabel: null,
    isSyncing: false,
    onSyncNow: () {},
  ),
);
