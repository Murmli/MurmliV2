import 'package:flutter_test/flutter_test.dart';

import 'account_access/random_account_access.dart';
import 'account_deletion/random_account_deletion.dart';
import 'disturbances/random_clock.dart';
import 'disturbances/random_fault.dart';
import 'disturbances/random_hold.dart';
import 'parking/random_parking.dart';
import 'random_step.dart';
import 'server_events/random_clock_jump.dart';
import 'server_events/random_server_event.dart';
import 'server_restore/random_server_restore.dart';
import 'sharing/random_sharing.dart';

void main() {
  test('the random sequences of a seed share no value', () {
    final steps = RandomStepGenerator(17);
    final faults = RandomFaultGenerator(17);
    final clocks = RandomClockGenerator(17, deviceCount: 5);
    final holds = RandomHoldGenerator(17);
    final serverEvents = RandomServerEventGenerator(17);
    final sharing = RandomSharingGenerator(17);
    final accountAccess = RandomAccountAccessGenerator(17);
    final jump = drawClockJump(17);
    final restore = drawServerRestore(17);
    final deletion = drawAccountDeletion(17);
    final parking = drawParking(17);
    final sequences = <String, Set<int>>{
      'steps': {},
      'faults': {},
      'clocks': {},
      'holds': {},
      'server events': {},
      'sharing': {},
      'account access': {},
      'clock jump': {jump.occurrence, jump.position},
      'server restore': {restore.occurrence, restore.snapshot, restore.restore},
      'account deletion': {
        deletion.occurrence,
        deletion.position,
        deletion.device,
        deletion.restarts,
      },
      'parking': {
        parking.device,
        parking.target,
        parking.failures,
        parking.restart,
        parking.processed,
      },
    };
    for (var index = 0; index < 100; index++) {
      final step = steps.next();
      sequences['steps']!.addAll([step.device, step.target]);
      sequences['faults']!.add(faults.next().fault);
      sequences['clocks']!.add(clocks.next().occurrence);
      sequences['holds']!.add(holds.next().occurrence);
      final (:occurrence, :kind, :target, :content, :user) = serverEvents
          .next();
      sequences['server events']!.addAll([
        occurrence,
        kind,
        target,
        content,
        user,
      ]);
      final drawnSharing = sharing.next();
      sequences['sharing']!.addAll([
        drawnSharing.occurrence,
        drawnSharing.kind,
        drawnSharing.target,
        drawnSharing.choice,
        drawnSharing.fault,
        drawnSharing.repetition,
      ]);
      final drawnAccess = accountAccess.next();
      sequences['account access']!.addAll([
        drawnAccess.occurrence,
        drawnAccess.user,
        drawnAccess.outcome,
        drawnAccess.combination,
      ]);
    }

    final union = {for (final values in sequences.values) ...values};
    final sharedValues = {
      for (final value in union)
        value: [
          for (final MapEntry(key: name, value: values) in sequences.entries)
            if (values.contains(value)) name,
        ],
    }..removeWhere((value, names) => names.length == 1);

    expect(
      union.length,
      sequences.values.fold(0, (sum, values) => sum + values.length),
      reason: 'shared values: $sharedValues',
    );
  });
}
