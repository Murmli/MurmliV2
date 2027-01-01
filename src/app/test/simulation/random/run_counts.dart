import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../../tool/sync_simulation/arguments.dart';
import '../environment/network_fault.dart';
import '../environment/request_hold.dart';
import '../recording/open_exchanges.dart';
import 'account_access/account_access_effects.dart';
import 'account_deletion/account_deletion.dart';
import 'disturbances/random_clock.dart';
import 'disturbances/random_fault.dart';
import 'disturbances/random_hold.dart';
import 'occurrence_counts.dart';
import 'parking/parking_event.dart';
import 'random_step.dart';
import 'server_events/clock_jump_effects.dart';
import 'server_events/random_server_event.dart';
import 'server_restore/restore_effects.dart';
import 'sharing/sharing_counts.dart';

/// Whether two devices of a batch had a sync request open at the same time.
enum BatchOverlap { overlapping, separate }

/// How often everything a run draws or provokes occurred.
class RunCounts {
  RunCounts(this._mode, {RunCounts? total})
    : actions = OccurrenceCounts(RandomAction.values, total: total?.actions),
      faults = OccurrenceCounts(faultsOf(_mode), total: total?.faults),
      serverEvents = OccurrenceCounts(
        ServerEventKind.values,
        total: total?.serverEvents,
      ),
      serverWriteResults = OccurrenceCounts(const [
        SyncResultStatus.applied,
        SyncResultStatus.ignored,
      ], total: total?.serverWriteResults),
      startOffsets = OccurrenceCounts(
        ClockOffset.values,
        total: total?.startOffsets,
      ),
      clockChanges = OccurrenceCounts(
        ClockOffset.values,
        total: total?.clockChanges,
      ),
      clockJumps = OccurrenceCounts(
        ClockJumpEffect.values,
        total: total?.clockJumps,
      ),
      parkings = OccurrenceCounts(ParkingEffect.values, total: total?.parkings),
      restores = OccurrenceCounts(RestoreEffect.values, total: total?.restores),
      accountDeletions = OccurrenceCounts(
        AccountDeletionEffect.values,
        total: total?.accountDeletions,
      ),
      accountAccessChanges = OccurrenceCounts(
        AccountAccessChangeKind.values,
        total: total?.accountAccessChanges,
      ),
      accountAccessEffects = OccurrenceCounts(
        AccountAccessEffect.values,
        total: total?.accountAccessEffects,
      ),
      accountAccessOverlaps = OccurrenceCounts(
        AccountAccessOverlap.values,
        total: total?.accountAccessOverlaps,
      ),
      rejections = OccurrenceCounts(
        SyncRejectionReason.values,
        total: total?.rejections,
      ),
      batches = OccurrenceCounts(BatchOverlap.values, total: total?.batches),
      requests = OccurrenceCounts(
        RequestOverlap.values,
        total: total?.requests,
      ),
      heldRounds = OccurrenceCounts(HoldPoint.values, total: total?.heldRounds),
      heldRoundActions = OccurrenceCounts(
        HeldRoundAction.values,
        total: total?.heldRoundActions,
      ),
      sharing = SharingCounts(total: total?.sharing);

  final SimulationMode _mode;
  final OccurrenceCounts<RandomAction> actions;
  final OccurrenceCounts<NetworkFault> faults;
  final OccurrenceCounts<ServerEventKind> serverEvents;
  final OccurrenceCounts<SyncResultStatus> serverWriteResults;
  final OccurrenceCounts<ClockOffset> startOffsets;

  /// By the offset the clock was set to.
  final OccurrenceCounts<ClockOffset> clockChanges;
  final OccurrenceCounts<ClockJumpEffect> clockJumps;
  final OccurrenceCounts<ParkingEffect> parkings;
  final OccurrenceCounts<RestoreEffect> restores;
  final OccurrenceCounts<AccountDeletionEffect> accountDeletions;
  final OccurrenceCounts<AccountAccessChangeKind> accountAccessChanges;
  final OccurrenceCounts<AccountAccessEffect> accountAccessEffects;
  final OccurrenceCounts<AccountAccessOverlap> accountAccessOverlaps;
  final OccurrenceCounts<SyncRejectionReason> rejections;

  final OccurrenceCounts<BatchOverlap> batches;

  /// Whether a request overlapped another one of the same device.
  final OccurrenceCounts<RequestOverlap> requests;
  final OccurrenceCounts<HoldPoint> heldRounds;
  final OccurrenceCounts<HeldRoundAction> heldRoundActions;
  final SharingCounts sharing;

  List<String> describe(String origin) => [
    for (final (name, counts) in [
      ('Actions', actions),
      ('Faults', faults),
      ('Server writes', serverEvents),
      ('Results of the server writes', serverWriteResults),
      ('Clocks at the start', startOffsets),
      ('Clock changes', clockChanges),
      ('Clock jumps and their effects', clockJumps),
      ('Parked commands', parkings),
      ('Restores of a snapshot and their effects', restores),
      ('Account deletions and their effects', accountDeletions),
      ('Changes of rights', accountAccessChanges),
      ('Effects of changed rights', accountAccessEffects),
      ('Rejections', rejections),
      ...sharing.named,
      if (_mode != SimulationMode.sequential) ...[
        ('Sharing beside other requests', sharing.overlaps),
        ('Changes of rights beside requests', accountAccessOverlaps),
        ('Batches', batches),
        ('Requests beside others of their device', requests),
      ],
      if (_mode == SimulationMode.overlapping) ...[
        ('Held rounds', heldRounds),
        ('Actions during held rounds', heldRoundActions),
      ],
    ])
      '$name of $origin: ${counts.describeWithMissing()}',
  ];
}
