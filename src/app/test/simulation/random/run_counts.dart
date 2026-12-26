import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../environment/network_fault.dart';
import 'disturbances/random_clock.dart';
import 'occurrence_counts.dart';
import 'random_step.dart';

/// Whether two devices of a batch had a sync request open at the same time.
enum BatchOverlap { overlapping, separate }

/// How often everything a run draws or provokes occurred.
class RunCounts {
  /// Also adds everything to [total].
  RunCounts({RunCounts? total})
    : actions = OccurrenceCounts(RandomAction.values, total: total?.actions),
      faults = OccurrenceCounts(NetworkFault.values, total: total?.faults),
      startOffsets = OccurrenceCounts(
        ClockOffset.values,
        total: total?.startOffsets,
      ),
      clockChanges = OccurrenceCounts(
        ClockOffset.values,
        total: total?.clockChanges,
      ),
      rejections = OccurrenceCounts(
        SyncRejectionReason.values,
        total: total?.rejections,
      ),
      batches = OccurrenceCounts(BatchOverlap.values, total: total?.batches);

  final OccurrenceCounts<RandomAction> actions;
  final OccurrenceCounts<NetworkFault> faults;
  final OccurrenceCounts<ClockOffset> startOffsets;

  /// By the offset the clock was set to.
  final OccurrenceCounts<ClockOffset> clockChanges;
  final OccurrenceCounts<SyncRejectionReason> rejections;

  /// Empty in the sequential mode.
  final OccurrenceCounts<BatchOverlap> batches;

  List<String> describe(String origin) => [
    for (final (name, counts) in [
      ('Actions', actions),
      ('Faults', faults),
      ('Clocks at the start', startOffsets),
      ('Clock changes', clockChanges),
      ('Rejections', rejections),
      if (batches.isNotEmpty) ('Batches', batches),
    ])
      '$name of $origin: ${counts.describeWithMissing()}',
  ];
}
