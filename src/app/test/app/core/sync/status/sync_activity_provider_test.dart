import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:flutter_test/flutter_test.dart';

import '../live/sync_scheduler_test_setup.dart';

void main() {
  schedulerTest('currentSyncActivity follows the scheduler through a '
      'completed and a failed round to signing out', (async, harness) {
    final activities = <SyncActivity>[];
    harness.container.listen(
      currentSyncActivityProvider,
      (_, activity) => activities.add(activity),
      fireImmediately: true,
    );
    startScheduler(async, harness);
    writeNoteAndWait(async, harness, 'note-a');
    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);

    expect(activities, [
      SyncActivity.stopped,
      SyncActivity.syncing,
      SyncActivity.idle,
      SyncActivity.syncing,
      SyncActivity.backingOff,
      SyncActivity.stopped,
    ]);
  });
}
