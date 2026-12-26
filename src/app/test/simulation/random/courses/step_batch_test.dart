import 'package:flutter_test/flutter_test.dart';

import '../../../../tool/sync_simulation/arguments.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import 'drawn_step.dart';
import 'step_batch.dart';

const _devices = ['device a', 'device b', 'device c'];

// The first value lets the change occur, the second picks the offset among the
// six a clock can be set to.
const _toFourSecondsAhead = (occurrence: 20, offset: 0);
const _toFourSecondsBehind = (occurrence: 40, offset: 1);
const _none = (occurrence: 1, offset: 2);

DrawnStep _step(
  int number, {
  int device = 0,
  int advance = 0,
  RandomClockChange? clockChange,
  bool hasClockJump = false,
}) => (
  number: number,
  step: (
    device: device,
    clockAdvance: Duration(milliseconds: advance),
    action: 0,
    target: 0,
    content: 0,
  ),
  fault: null,
  clockChange: clockChange,
  hold: null,
  serverEvent: null,
  hasClockJump: hasClockJump,
);

void main() {
  List<DrawnStep> draw(
    int seed, {
    required int count,
    SimulationMode mode = SimulationMode.sequential,
  }) => drawSteps(
    seed,
    mode: mode,
    count: count,
    clockGenerator: RandomClockGenerator(seed, deviceCount: _devices.length),
  ).toList();

  test('batchesOf_FifteenSteps_TakesSixAtATimeAndThenTheRest', () {
    final batches = batchesOf([
      for (var number = 1; number <= 15; number++) _step(number),
    ]);

    expect(
      [for (final batch in batches) (batch.firstNumber, batch.lastNumber)],
      [(1, 6), (7, 12), (13, 15)],
    );
  });

  test('batchesOf_NoStepLeft_AddsNoEmptyBatch', () {
    final steps = [for (var number = 1; number <= 12; number++) _step(number)];

    expect(batchesOf(steps), hasLength(2));
  });

  test('clockAdvance_SeveralSteps_IsTheirSum', () {
    final batch = StepBatch([
      _step(1, advance: 300),
      _step(2, device: 1, advance: 20),
      _step(3, advance: 4),
    ]);

    expect(batch.clockAdvance, const Duration(milliseconds: 324));
  });

  test('hasClockJump_JumpBeforeAnyStep_IsThatOfTheBatch', () {
    expect(
      StepBatch([_step(1), _step(2, hasClockJump: true)]).hasClockJump,
      isTrue,
    );
    expect(StepBatch([_step(1), _step(2)]).hasClockJump, isFalse);
  });

  test('stepsOf_MixedSteps_KeepsTheDeviceAndTheOrderOfEach', () {
    final batch = StepBatch([
      _step(1, device: 4),
      _step(2, device: 3),
      _step(3, device: 1),
      _step(4),
    ]);

    List<int> numbersOf(String device) => [
      for (final drawn in batch.stepsOf(device, _devices)) drawn.number,
    ];

    expect(numbersOf('device a'), [2, 4]);
    expect(numbersOf('device b'), [1, 3]);
    expect(numbersOf('device c'), isEmpty);
  });

  test('pickLastClockChange_SeveralChanges_TakesOnlyTheLast', () {
    ClockOffset? pick(List<RandomClockChange?> changes) => pickLastClockChange([
      for (final change in changes) _step(1, clockChange: change),
    ], current: Duration.zero);

    expect(
      pick([_toFourSecondsAhead, _toFourSecondsBehind, _none]),
      ClockOffset.fourSecondsBehind,
    );
    expect(pick([_none, null]), isNull);
  });

  test('drawSteps_SeedWithClockChanges_DrawsWhatTheGeneratorsDraw', () {
    final seed = Iterable<int>.generate(100).firstWhere(
      (seed) => RandomClockGenerator(
        seed,
        deviceCount: _devices.length,
      ).changesClocks,
    );
    final steps = RandomStepGenerator(seed);
    final clocks = RandomClockGenerator(seed, deviceCount: _devices.length);

    for (final drawn in draw(seed, count: 20)) {
      expect(drawn.step, steps.next());
      expect(drawn.clockChange, clocks.next());
    }
  });

  test('drawSteps_SeedWithoutClockChanges_LeavesTheClocks', () {
    // Draws no clock changes, as the test of the generator shows.
    expect(
      draw(17, count: 100).map((drawn) => drawn.clockChange),
      everyElement(isNull),
    );
  });

  test('drawSteps_AnyMode_JumpsBeforeTheDrawnStepOnly', () {
    final jumpStep = pickClockJumpStep(drawClockJump(1), stepCount: 100);

    expect(jumpStep, isNotNull);
    for (final mode in SimulationMode.values) {
      expect(
        [
          for (final drawn in draw(1, count: 100, mode: mode))
            if (drawn.hasClockJump) drawn.number,
        ],
        [jumpStep],
      );
    }
  });

  test('drawSteps_AnyMode_DrawsTheSameServerEvents', () {
    final generator = RandomServerEventGenerator(17);
    final events = [
      for (var index = 0; index < 100; index++)
        pickServerEvent(generator.next()),
    ];

    for (final mode in SimulationMode.values) {
      expect(
        draw(17, count: 100, mode: mode).map((drawn) => drawn.serverEvent),
        events,
      );
    }
  });

  test('drawSteps_AnyMode_DrawsTheSameStepsAndHoldsOnlyWhenOverlapping', () {
    final holds = RandomHoldGenerator(17);
    final drawnHolds = [
      for (var index = 0; index < 50; index++) pickHold(holds.next()),
    ];

    for (final mode in SimulationMode.values) {
      final steps = draw(17, count: 50, mode: mode);
      expect(
        steps.map((drawn) => drawn.step),
        draw(17, count: 50).map((drawn) => drawn.step),
      );
      expect(
        steps.map((drawn) => drawn.hold),
        mode == SimulationMode.overlapping ? drawnHolds : everyElement(isNull),
      );
    }
  });
}
