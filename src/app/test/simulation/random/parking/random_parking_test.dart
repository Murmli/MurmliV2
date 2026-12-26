import 'package:flutter_test/flutter_test.dart';

import '../account_deletion/random_account_deletion.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_restore/random_server_restore.dart';
import 'random_parking.dart';

void main() {
  test('a seed keeps the parking it had in earlier versions', () {
    expect(drawParking(17), (
      device: 2630044172,
      target: 1814949465,
      failures: 3368635579,
      restart: 2668638030,
      processed: 2800060359,
    ));
  });

  test('the parking of a seed shares no value with its other sequences', () {
    final steps = RandomStepGenerator(17);
    final faults = RandomFaultGenerator(17);
    final clocks = RandomClockGenerator(17, deviceCount: 3);
    final holds = RandomHoldGenerator(17);
    final serverEvents = RandomServerEventGenerator(17);
    final jump = drawClockJump(17);
    final restore = drawServerRestore(17);
    final deletion = drawAccountDeletion(17);
    final others = {
      jump.occurrence,
      jump.position,
      restore.occurrence,
      restore.snapshot,
      restore.restore,
      deletion.occurrence,
      deletion.position,
      deletion.device,
      deletion.restarts,
    };
    for (var index = 0; index < 100; index++) {
      final step = steps.next();
      others.addAll([
        step.device,
        step.target,
        faults.next().fault,
        clocks.next().occurrence,
        holds.next().occurrence,
        serverEvents.next().occurrence,
      ]);
    }

    final (:device, :target, :failures, :restart, :processed) = drawParking(17);
    expect(
      {device, target, failures, restart, processed}.intersection(others),
      isEmpty,
    );
  });

  List<ParkingPlan> plansOfJumpingRuns({required int lastSeed}) => [
    for (var seed = 1; seed <= lastSeed; seed++)
      if (pickClockJumpStep(drawClockJump(seed), stepCount: 400) != null)
        planParking(drawParking(seed)),
  ];

  test('the seeds 1 to 5 park a new list and a renamed one, after one and five '
      'failures, with and without a restart', () {
    final plans = plansOfJumpingRuns(lastSeed: 5);

    expect(plans.map((plan) => plan.target), containsAll(ParkingTarget.values));
    expect(plans.map((plan) => plan.failuresBeforeJump), containsAll([1, 5]));
    expect(plans.map((plan) => plan.restarts), containsAll([true, false]));
  });

  test('the server applied the command before in about every fourth run', () {
    final plans = [
      for (var seed = 0; seed < 10000; seed++) planParking(drawParking(seed)),
    ];

    expect(
      plans.where((plan) => plan.isProcessedBefore).length,
      closeTo(2500, 250),
    );
  });

  test('the seeds 1 to 50 have every kind of parking', () {
    final plans = plansOfJumpingRuns(lastSeed: 50);

    expect(plans.map((plan) => plan.target), containsAll(ParkingTarget.values));
    expect(plans.map((plan) => plan.failuresBeforeJump), containsAll([1, 5]));
    expect(plans.map((plan) => plan.restarts), containsAll([true, false]));
    expect(
      plans.map((plan) => plan.isProcessedBefore),
      containsAll([true, false]),
    );
  });
}
