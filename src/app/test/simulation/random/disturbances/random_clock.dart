import 'dart:math';

import '../random_step.dart';

const _stepsPerClockChange = 20;
const _runsPerChangingRun = 4;

/// How far the clock of a device is from the time of the server.
enum ClockOffset {
  exact(Duration.zero),
  fourSecondsAhead(Duration(seconds: 4)),
  fourSecondsBehind(Duration(seconds: -4)),
  threeMinutesAhead(Duration(minutes: 3)),
  threeMinutesBehind(Duration(minutes: -3)),
  fiveHoursAhead(Duration(hours: 5)),
  fiveHoursBehind(Duration(hours: -5));

  const ClockOffset(this.duration);

  final Duration duration;
}

/// The raw values of the clock change of one step.
typedef RandomClockChange = ({int occurrence, int offset});

/// Draws the clocks of a run first and then both values for every step, used
/// or not, so that they depend neither on the state of the run nor on its
/// length. It has a sequence of its own, which leaves the steps and the faults
/// of the seed as they are.
class RandomClockGenerator {
  RandomClockGenerator(int seed, {required int deviceCount})
    : _random = Random(seed + rawValues) {
    startOffsets = [
      for (var device = 0; device < deviceCount; device++)
        pickTarget(_random.nextInt(rawValues), ClockOffset.values),
    ];
    changesClocks = _random.nextInt(rawValues) % _runsPerChangingRun == 0;
  }

  final Random _random;

  /// One per device.
  late final List<ClockOffset> startOffsets;

  late final bool changesClocks;

  RandomClockChange next() => (
    occurrence: _random.nextInt(rawValues),
    offset: _random.nextInt(rawValues),
  );
}

/// Null leaves the clock as it is. A change never picks the [current] offset.
ClockOffset? pickClockChange(
  RandomClockChange drawn, {
  required Duration current,
}) => drawn.occurrence % _stepsPerClockChange == 0
    ? pickTarget(drawn.offset, [
        for (final offset in ClockOffset.values)
          if (offset.duration != current) offset,
      ])
    : null;
