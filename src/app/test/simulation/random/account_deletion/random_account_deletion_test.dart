import 'package:flutter_test/flutter_test.dart';

import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_restore/random_server_restore.dart';
import 'random_account_deletion.dart';

void main() {
  ({int? jump, bool hasRestore, int? deletion}) runOf(
    int seed, {
    int stepCount = 100,
  }) {
    final jump = pickClockJumpStep(drawClockJump(seed), stepCount: stepCount);
    final hasRestore =
        pickRestoreSteps(
          drawServerRestore(seed),
          stepCount: stepCount,
          hasClockJump: jump != null,
        ) !=
        null;
    return (
      jump: jump,
      hasRestore: hasRestore,
      deletion: pickAccountDeletionStep(
        drawAccountDeletion(seed),
        stepCount: stepCount,
        clockJumpStep: jump,
        hasRestore: hasRestore,
      ),
    );
  }

  test('a seed keeps the deletion it had in earlier versions', () {
    expect(drawAccountDeletion(17), (
      occurrence: 364179327,
      position: 1235053781,
      device: 2620623620,
      restarts: 3531765383,
    ));
  });

  test('the deletion of a seed shares no value with its other sequences', () {
    final steps = RandomStepGenerator(17);
    final faults = RandomFaultGenerator(17);
    final clocks = RandomClockGenerator(17, deviceCount: 3);
    final holds = RandomHoldGenerator(17);
    final serverEvents = RandomServerEventGenerator(17);
    final jump = drawClockJump(17);
    final restore = drawServerRestore(17);
    final others = {
      jump.occurrence,
      jump.position,
      restore.occurrence,
      restore.snapshot,
      restore.restore,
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

    final (:occurrence, :position, :device, :restarts) = drawAccountDeletion(
      17,
    );
    expect(
      {occurrence, position, device, restarts}.intersection(others),
      isEmpty,
    );
  });

  test('about every third run without a restore deletes the account, with a '
      'clock jump as often as without', () {
    final runs = [for (var seed = 0; seed < 10000; seed++) runOf(seed)];

    for (final jumps in [true, false]) {
      final candidates = runs
          .where((run) => !run.hasRestore && (run.jump != null) == jumps)
          .toList();
      expect(
        candidates.where((run) => run.deletion != null).length,
        closeTo(candidates.length / 3, candidates.length * 0.03),
      );
    }
    expect(
      runs.where((run) => run.hasRestore && run.deletion != null),
      isEmpty,
    );
  });

  test('the deletions hit every step of the middle half, but never the one of '
      'the clock jump', () {
    for (final (stepCount, first, last) in [(100, 25, 75), (7, 2, 5)]) {
      final runs = [
        for (var seed = 0; seed < 5000; seed++)
          runOf(seed, stepCount: stepCount),
      ];

      expect(
        {
          for (final run in runs)
            if (run.jump == null) ?run.deletion,
        },
        {for (var step = first; step <= last; step++) step},
      );
      expect(
        runs.where((run) => run.jump != null && run.deletion == run.jump),
        isEmpty,
      );
    }
    expect(
      pickAccountDeletionStep(
        (occurrence: 0, position: 50, device: 0, restarts: 0),
        stepCount: 100,
        clockJumpStep: 75,
        hasRestore: false,
      ),
      76,
    );
  });

  test('a run of one step keeps the account', () {
    expect(
      pickAccountDeletionStep(
        (occurrence: 0, position: 0, device: 0, restarts: 0),
        stepCount: 1,
        clockJumpStep: null,
        hasRestore: false,
      ),
      isNull,
    );
  });

  test('the seeds 1 to 5 have a run with a deletion and one with neither jump, '
      'restore nor deletion', () {
    final runs = [for (var seed = 1; seed <= 5; seed++) runOf(seed)];

    expect(runs.where((run) => run.deletion != null), isNotEmpty);
    expect(runs, contains((jump: null, hasRestore: false, deletion: null)));
  });
}
