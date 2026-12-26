import 'dart:math';

import '../random_step.dart';

const _runsPerRestoringRun = 2;

enum DatabaseEvent { snapshot, restore }

/// The raw values of the restore of a run.
typedef RandomServerRestore = ({int occurrence, int snapshot, int restore});

/// The numbers of the steps before which the server takes its snapshot and goes
/// back to it.
typedef RestoreSteps = ({int snapshot, int restore});

/// Draws every value, used or not, from a sequence of its own, which leaves
/// everything else the seed draws as it is.
RandomServerRestore drawServerRestore(int seed) {
  // This offset gives the default seeds 1 to 5 runs with a clock jump, with a
  // restore and with neither.
  final random = Random(seed + 5 * rawValues);
  return (
    occurrence: random.nextInt(rawValues),
    snapshot: random.nextInt(rawValues),
    restore: random.nextInt(rawValues),
  );
}

/// The snapshot falls into the second quarter of the run, the restore into the
/// third. Null leaves the server alone.
RestoreSteps? pickRestoreSteps(
  RandomServerRestore drawn, {
  required int stepCount,
  required bool hasClockJump,
}) {
  final beforeSecond = stepCount ~/ 4;
  final half = stepCount ~/ 2;
  final lastOfThird = stepCount * 3 ~/ 4;
  return !hasClockJump &&
          drawn.occurrence % _runsPerRestoringRun == 0 &&
          beforeSecond < half &&
          half < lastOfThird
      ? (
          snapshot: beforeSecond + 1 + drawn.snapshot % (half - beforeSecond),
          restore: half + 1 + drawn.restore % (lastOfThird - half),
        )
      : null;
}
