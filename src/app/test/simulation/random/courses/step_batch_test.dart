import 'package:flutter_test/flutter_test.dart';

import '../../../../tool/sync_simulation/arguments.dart';
import '../account_access/random_account_access.dart';
import '../account_deletion/random_account_deletion.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_restore/random_server_restore.dart';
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
  DatabaseEvent? databaseEvent,
  RandomAccountDeletion? accountDeletion,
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
  databaseEvent: databaseEvent,
  accountDeletion: accountDeletion,
  sharing: null,
  accountAccess: null,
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

  group('database events', () {
    List<DatabaseEvent?> eventsOf(
      Map<int, DatabaseEvent> events, {
      int stepCount = 18,
    }) => [
      for (final batch in batchesOf([
        for (var number = 1; number <= stepCount; number++)
          _step(number, databaseEvent: events[number]),
      ]))
        batch.databaseEvent,
    ];

    test('batchesOf_EventsInTwoBatches_ComeBeforeTheirOwn', () {
      expect(eventsOf({6: DatabaseEvent.snapshot, 13: DatabaseEvent.restore}), [
        DatabaseEvent.snapshot,
        null,
        DatabaseEvent.restore,
      ]);
    });

    test('batchesOf_BothEventsInOneBatch_RestoreWaitsForTheNext', () {
      expect(eventsOf({7: DatabaseEvent.snapshot, 12: DatabaseEvent.restore}), [
        null,
        DatabaseEvent.snapshot,
        DatabaseEvent.restore,
      ]);
    });
  });

  group('account deletion', () {
    const deletion = (occurrence: 0, position: 1, device: 2, restarts: 3);

    List<RandomAccountDeletion?> deletionsOf({
      required int deletionStep,
      int? jumpStep,
    }) => [
      for (final batch in batchesOf([
        for (var number = 1; number <= 18; number++)
          _step(
            number,
            hasClockJump: number == jumpStep,
            accountDeletion: number == deletionStep ? deletion : null,
          ),
      ]))
        batch.accountDeletion,
    ];

    test('batchesOf_DeletionAndJumpInTwoBatches_ComesBeforeItsOwn', () {
      expect(deletionsOf(deletionStep: 12, jumpStep: 6), [
        null,
        deletion,
        null,
      ]);
    });

    test('batchesOf_DeletionAndJumpInOneBatch_WaitsForTheNext', () {
      expect(deletionsOf(deletionStep: 7, jumpStep: 12), [
        null,
        null,
        deletion,
      ]);
    });

    test('drawSteps_AnyMode_DeletesBeforeTheDrawnStepOnly', () {
      final drawn = drawAccountDeletion(1);
      final step = pickAccountDeletionStep(
        drawn,
        stepCount: 100,
        clockJumpStep: pickClockJumpStep(drawClockJump(1), stepCount: 100),
        hasRestore: false,
      );

      for (final mode in SimulationMode.values) {
        expect(
          [
            for (final drawnStep in draw(1, count: 100, mode: mode))
              if (drawnStep.accountDeletion case final deletion?)
                (drawnStep.number, deletion),
          ],
          [(step, drawn)],
        );
      }
    });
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

  test('drawSteps_AnyMode_GoesBackBeforeTheDrawnStepsOnly', () {
    final steps = pickRestoreSteps(
      drawServerRestore(4),
      stepCount: 100,
      hasClockJump: false,
    )!;

    for (final mode in SimulationMode.values) {
      expect(
        [
          for (final drawn in draw(4, count: 100, mode: mode))
            if (drawn.databaseEvent case final event?) (drawn.number, event),
        ],
        [
          (steps.snapshot, DatabaseEvent.snapshot),
          (steps.restore, DatabaseEvent.restore),
        ],
      );
    }
  });

  test('drawSteps_ManySeeds_NeverJumpAndGoBackInOneRun', () {
    final runs = [
      for (var seed = 0; seed < 200; seed++)
        () {
          final steps = draw(seed, count: 20);
          return (
            hasClockJump: steps.any((drawn) => drawn.hasClockJump),
            hasRestore: steps.any((drawn) => drawn.databaseEvent != null),
          );
        }(),
    ];

    expect(runs, isNot(contains((hasClockJump: true, hasRestore: true))));
    expect(runs, contains((hasClockJump: true, hasRestore: false)));
    expect(runs, contains((hasClockJump: false, hasRestore: true)));
  });

  test('drawSteps_AnyMode_SharesListsAtTheSameSteps', () {
    final stepsOfSeed1 = draw(1, count: 100);
    expect(stepsOfSeed1.where((drawn) => drawn.hasClockJump), isNotEmpty);
    expect(
      stepsOfSeed1.where((drawn) => drawn.accountDeletion != null),
      isNotEmpty,
    );
    expect(
      draw(4, count: 100).where((drawn) => drawn.databaseEvent != null),
      isNotEmpty,
    );
    for (final seed in [1, 2, 4]) {
      final sharing = [
        for (final drawn in draw(seed, count: 100)) drawn.sharing,
      ];
      expect(sharing, contains(isNotNull));
      for (final mode in SimulationMode.values) {
        expect(
          draw(seed, count: 100, mode: mode).map((drawn) => drawn.sharing),
          sharing,
        );
      }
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

  test('drawSteps_AnyMode_HitsTheSameAccountsWithChangedRights', () {
    final generator = RandomAccountAccessGenerator(17);
    final hits = [
      for (var index = 0; index < 100; index++)
        pickAccountAccessHit(generator.next()),
    ];

    expect(hits, contains(isNotNull));
    for (final mode in SimulationMode.values) {
      expect(
        draw(17, count: 100, mode: mode).map((drawn) => drawn.accountAccess),
        hits,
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
