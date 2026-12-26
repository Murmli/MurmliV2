import 'dart:math';

import '../../recording/parking/parking_rule.dart';
import '../random_step.dart';

const _parkingsPerProcessedCommand = 4;

/// Which command the app has to park.
enum ParkingTarget { create, rename }

/// The raw values of the parking of a run.
typedef RandomParking = ({
  int device,
  int target,
  int failures,
  int restart,
  int processed,
});

/// [restarts] tells that the device restarts before the jump and again after
/// parking the command, [isProcessedBefore] that the server applies the command
/// although the device never learns of it.
typedef ParkingPlan = ({
  ParkingTarget target,
  int failuresBeforeJump,
  bool restarts,
  bool isProcessedBefore,
});

/// Draws every value, used or not, from a sequence of its own, which leaves
/// everything else the seed draws as it is.
RandomParking drawParking(int seed) {
  // This offset gives the default seeds 1 and 3, whose clocks jump, different
  // plans.
  final random = Random(seed + 21 * rawValues);
  return (
    device: random.nextInt(rawValues),
    target: random.nextInt(rawValues),
    failures: random.nextInt(rawValues),
    restart: random.nextInt(rawValues),
    processed: random.nextInt(rawValues),
  );
}

ParkingPlan planParking(RandomParking drawn) => (
  target: pickTarget(drawn.target, ParkingTarget.values),
  // One failure leaves the fifth to come after the jump, five leave only the
  // hour to pass.
  failuresBeforeJump: drawn.failures.isEven ? 1 : failuresBeforeParking,
  restarts: drawn.restart.isEven,
  isProcessedBefore: drawn.processed % _parkingsPerProcessedCommand == 0,
);
