import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../ui_kit/hooks/use_restartable_delay.dart';
import '../../models/sync_status/sync_status.dart';

const _settlingTime = Duration(seconds: 2);

/// Turns [status] into the one to show, so a quick sync after a change does
/// not flicker: leaving [SyncStatus.synced] shows only once it has lasted 2
/// seconds, except for [SyncStatus.offline] and [SyncStatus.postponed]. Every
/// other change shows at once.
SyncStatus useSettledSyncStatus(
  SyncStatus status, {
  SyncStatus initiallyShown = SyncStatus.synced,
}) {
  final isSynced = status == SyncStatus.synced;
  final hasSettled = useValueNotifier(false, [isSynced]);
  final startSettling = useRestartableDelay(
    _settlingTime,
    () => hasSettled.value = true,
  );
  useEffect(() {
    if (!isSynced) {
      startSettling();
    }
    return null;
  }, [isSynced]);
  final shown = useRef(initiallyShown);
  final showsStatus =
      useValueListenable(hasSettled) ||
      status == SyncStatus.offline ||
      status == SyncStatus.postponed ||
      shown.value != SyncStatus.synced;
  return shown.value = showsStatus ? status : SyncStatus.synced;
}
