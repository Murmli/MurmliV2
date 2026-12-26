import 'dart:math';

import '../random_step.dart';

const _runsPerDeletingRun = 3;

/// The raw values of the account deletion of a run. The restarts hold one bit
/// for every device.
typedef RandomAccountDeletion = ({
  int occurrence,
  int position,
  int device,
  int restarts,
});

/// Draws every value, used or not, from a sequence of its own, which leaves
/// everything else the seed draws as it is.
RandomAccountDeletion drawAccountDeletion(int seed) {
  // This offset lets some of the default seeds 1 to 5 delete the account and
  // leaves one without a clock jump, a restore and a deletion.
  final random = Random(seed + 8 * rawValues);
  return (
    occurrence: random.nextInt(rawValues),
    position: random.nextInt(rawValues),
    device: random.nextInt(rawValues),
    restarts: random.nextInt(rawValues),
  );
}

/// The number of the step before which the account is deleted, in the middle
/// half of the run or right after it if the clocks jump before its last step.
/// Null keeps the account.
int? pickAccountDeletionStep(
  RandomAccountDeletion drawn, {
  required int stepCount,
  required int? clockJumpStep,
  required bool hasRestore,
}) {
  final first = (stepCount / 4).ceil();
  final last = stepCount * 3 ~/ 4;
  if (hasRestore ||
      drawn.occurrence % _runsPerDeletingRun != 0 ||
      first > last) {
    return null;
  }
  final step = first + drawn.position % (last - first + 1);
  return step == clockJumpStep ? step + 1 : step;
}
