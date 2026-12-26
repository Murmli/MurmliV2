import 'package:flutter_test/flutter_test.dart';

import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import 'random_server_event.dart';

void main() {
  List<RandomServerEvent> draw(int seed, int count) {
    final generator = RandomServerEventGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a longer run of a seed starts with the events of a shorter one', () {
    expect(draw(17, 400).take(100), draw(17, 100));
  });

  test('a seed keeps the events it had in earlier versions', () {
    expect(draw(17, 2), [
      (
        occurrence: 2903319205,
        kind: 2215750612,
        target: 406695051,
        content: 2345883415,
      ),
      (
        occurrence: 3026468530,
        kind: 75536380,
        target: 1385058988,
        content: 740844159,
      ),
    ]);
  });

  test('two seeds draw different events', () {
    expect(draw(17, 100), isNot(draw(18, 100)));
  });

  test('the events of a seed share no value with its other sequences', () {
    final steps = RandomStepGenerator(17);
    final faults = RandomFaultGenerator(17);
    final clocks = RandomClockGenerator(17, deviceCount: 3);
    final holds = RandomHoldGenerator(17);
    final others = <int>{};
    for (var index = 0; index < 100; index++) {
      final step = steps.next();
      others.addAll([
        step.device,
        step.target,
        faults.next().fault,
        clocks.next().occurrence,
        holds.next().occurrence,
      ]);
    }

    expect(
      {
        for (final (:occurrence, :kind, :target, :content) in draw(
          17,
          100,
        )) ...{occurrence, kind, target, content},
      }.intersection(others),
      isEmpty,
    );
  });

  test('the server writes at one step in twelve', () {
    const count = 60000;

    expect(
      draw(17, count).map(pickServerEvent).nonNulls.length,
      closeTo(count / 12, count * 0.005),
    );
  });

  group('pickServerEventKind', () {
    Set<ServerEventKind?> pickAll({
      required int createdNoteCount,
      required bool hasTarget,
    }) => {
      for (var value = 0; value < 100; value++)
        pickServerEventKind(
          value,
          createdNoteCount: createdNoteCount,
          hasTarget: hasTarget,
        ),
    };

    test('a target allows every kind', () {
      expect(
        pickAll(createdNoteCount: 9, hasTarget: true),
        ServerEventKind.values.toSet(),
      );
    });

    test('without a target the server can only create', () {
      expect(pickAll(createdNoteCount: 0, hasTarget: false), {
        ServerEventKind.createNote,
      });
    });

    test('the server creates no eleventh note', () {
      expect(
        pickAll(createdNoteCount: 10, hasTarget: true),
        ServerEventKind.values.toSet().difference({ServerEventKind.createNote}),
      );
      expect(pickAll(createdNoteCount: 10, hasTarget: false), {null});
    });
  });
}
