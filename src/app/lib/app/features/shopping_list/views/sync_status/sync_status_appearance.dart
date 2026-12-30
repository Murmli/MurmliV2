import 'package:flutter/widgets.dart';

import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/sync_status/sync_status.dart';

extension SyncStatusAppearance on SyncStatus {
  IconData get symbol => switch (this) {
    SyncStatus.synced => Symbols.cloud_done_rounded,
    SyncStatus.syncing => Symbols.cloud_sync_rounded,
    SyncStatus.waiting => Symbols.cloud_upload_rounded,
    SyncStatus.offline => Symbols.cloud_off_rounded,
    SyncStatus.failing || SyncStatus.postponed => Symbols.cloud_alert_rounded,
  };

  bool get needsAttention => switch (this) {
    SyncStatus.synced || SyncStatus.syncing => false,
    SyncStatus.waiting ||
    SyncStatus.offline ||
    SyncStatus.failing ||
    SyncStatus.postponed => true,
  };
}
