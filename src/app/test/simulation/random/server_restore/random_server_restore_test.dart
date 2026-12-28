import 'package:flutter_test/flutter_test.dart';

import '../server_events/random_clock_jump.dart';
import 'random_server_restore.dart';

void main() {
  bool hasClockJump(int seed, {required int stepCount}) =>
      pickClockJumpStep(drawClockJump(seed), stepCount: stepCount) != null;

  RestoreSteps? stepsOf(
    int seed, {
    required int stepCount,
    bool hasClockJump = false,
  }) => pickRestoreSteps(
    drawServerRestore(seed),
    stepCount: stepCount,
    hasClockJump: hasClockJump,
  );

  test('a seed keeps the restore it had in earlier versions', () {
    expect(drawServerRestore(17), (
      occurrence: 3920491236,
      snapshot: 2791354088,
      restore: 2589566581,
    ));
  });

  test('about every fourth run has a restore, none of them a clock jump', () {
    const count = 10000;
    final restoring = [
      for (var seed = 0; seed < count; seed++)
        ?stepsOf(
          seed,
          stepCount: 100,
          hasClockJump: hasClockJump(seed, stepCount: 100),
        ),
    ];

    expect(restoring.length, closeTo(count / 4, count * 0.02));
    expect([
      for (var seed = 0; seed < 100; seed++)
        ?stepsOf(seed, stepCount: 100, hasClockJump: true),
    ], isEmpty);
  });

  test('the snapshot hits every step of the second quarter, the restore every '
      'one of the third', () {
    for (final (stepCount, snapshots, restores) in [
      (100, (26, 50), (51, 75)),
      (7, (2, 3), (4, 5)),
      (4, (2, 2), (3, 3)),
    ]) {
      final picked = [
        for (var seed = 0; seed < 2000; seed++)
          ?stepsOf(seed, stepCount: stepCount),
      ];

      expect(
        {for (final steps in picked) steps.snapshot},
        {for (var step = snapshots.$1; step <= snapshots.$2; step++) step},
      );
      expect(
        {for (final steps in picked) steps.restore},
        {for (var step = restores.$1; step <= restores.$2; step++) step},
      );
    }
  });

  test('a run too short for both has no restore', () {
    for (var stepCount = 1; stepCount <= 3; stepCount++) {
      expect(
        pickRestoreSteps(
          (occurrence: 0, snapshot: 0, restore: 0),
          stepCount: stepCount,
          hasClockJump: false,
        ),
        stepCount == 3 ? (snapshot: 1, restore: 2) : isNull,
      );
    }
  });

  test('the seeds 1 to 5 have runs with a restore and with neither', () {
    final runs = [
      for (var seed = 1; seed <= 5; seed++)
        () {
          final jumps = hasClockJump(seed, stepCount: 100);
          return (
            hasJump: jumps,
            hasRestore:
                stepsOf(seed, stepCount: 100, hasClockJump: jumps) != null,
          );
        }(),
    ];

    expect(runs, contains((hasJump: false, hasRestore: true)));
    expect(runs, contains((hasJump: false, hasRestore: false)));
  });
}
