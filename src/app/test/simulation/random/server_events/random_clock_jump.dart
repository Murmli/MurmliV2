import 'dart:math';

import '../random_step.dart';

const _runsPerJumpingRun = 2;

/// Longer than the server keeps deletions (1 h) and processed commands (10
/// minutes more).
const clockJump = Duration(minutes: 75);

/// The raw values of the clock jump of a run.
typedef RandomClockJump = ({int occurrence, int position});

/// Draws both values, used or not, from a sequence of its own, which leaves
/// everything else the seed draws as it is.
RandomClockJump drawClockJump(int seed) {
  // This offset gives the default seeds 1 to 5 runs with and without a jump.
  final random = Random(seed + 4 * rawValues);
  return (
    occurrence: random.nextInt(rawValues),
    position: random.nextInt(rawValues),
  );
}

/// The number of the step before which the clocks jump, in the middle half of
/// the run. Null leaves the clocks alone.
int? pickClockJumpStep(RandomClockJump drawn, {required int stepCount}) {
  final first = (stepCount / 4).ceil();
  final last = stepCount * 3 ~/ 4;
  return drawn.occurrence % _runsPerJumpingRun == 0 && first <= last
      ? first + drawn.position % (last - first + 1)
      : null;
}
