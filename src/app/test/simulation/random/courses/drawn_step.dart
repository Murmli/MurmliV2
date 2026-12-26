import '../../environment/network_fault.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../random_step.dart';

/// Everything a run draws for one step. The number counts from 1. Without a
/// clock change the run leaves the clocks as they are.
typedef DrawnStep = ({
  int number,
  RandomStep step,
  DrawnFault? fault,
  RandomClockChange? clockChange,
});

/// The same steps in every mode.
Iterable<DrawnStep> drawSteps(
  int seed, {
  required int count,
  required RandomClockGenerator clockGenerator,
}) sync* {
  final generator = RandomStepGenerator(seed);
  final faultGenerator = RandomFaultGenerator(seed);
  for (var number = 1; number <= count; number++) {
    final clockChange = clockGenerator.next();
    yield (
      number: number,
      step: generator.next(),
      fault: pickFault(faultGenerator.next()),
      clockChange: clockGenerator.changesClocks ? clockChange : null,
    );
  }
}

/// The last clock change the [steps] of one device demand, or null.
ClockOffset? pickLastClockChange(
  List<DrawnStep> steps, {
  required Duration current,
}) => [
  for (final drawn in steps)
    if (drawn.clockChange case final clockChange?)
      ?pickClockChange(clockChange, current: current),
].lastOrNull;
