import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../simulated_device_setup.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import 'random_clock_jump.dart';
import 'random_server_event.dart';

void main() {
  int? jumpStepOf(int seed, {required int stepCount}) =>
      pickClockJumpStep(drawClockJump(seed), stepCount: stepCount);

  test('a seed keeps the clock jump it had in earlier versions', () {
    expect(drawClockJump(17), (occurrence: 3972061612, position: 2707563626));
  });

  test('the clock jump of a seed shares no value with its other sequences', () {
    final steps = RandomStepGenerator(17);
    final faults = RandomFaultGenerator(17);
    final clocks = RandomClockGenerator(17, deviceCount: 3);
    final holds = RandomHoldGenerator(17);
    final serverEvents = RandomServerEventGenerator(17);
    final others = <int>{};
    for (var index = 0; index < 100; index++) {
      final step = steps.next();
      others.addAll([
        step.device,
        step.target,
        faults.next().fault,
        clocks.next().occurrence,
        holds.next().occurrence,
        serverEvents.next().occurrence,
      ]);
    }

    final (:occurrence, :position) = drawClockJump(17);
    expect({occurrence, position}.intersection(others), isEmpty);
  });

  test('about every second run has a jump', () {
    const count = 10000;
    final jumps = [
      for (var seed = 0; seed < count; seed++)
        ?jumpStepOf(seed, stepCount: 100),
    ];

    expect(jumps.length, closeTo(count / 2, count * 0.02));
  });

  test('the jumps hit every step of the middle half and no other', () {
    for (final (stepCount, first, last) in [(100, 25, 75), (7, 2, 5)]) {
      expect(
        {
          for (var seed = 0; seed < 2000; seed++)
            ?jumpStepOf(seed, stepCount: stepCount),
        },
        {for (var step = first; step <= last; step++) step},
      );
    }
  });

  test('a run of one step has no jump', () {
    expect(pickClockJumpStep((occurrence: 0, position: 0), stepCount: 1), null);
  });

  test('the seeds 1 to 5 have runs with and without a jump', () {
    final steps = [
      for (var seed = 1; seed <= 5; seed++) jumpStepOf(seed, stepCount: 100),
    ];

    expect(steps, contains(isNull));
    expect(steps, contains(isNotNull));
  });

  group('jump of the clock', () {
    late List<String> requests;

    Future<void> jump({required int cleanupStatus}) async {
      final server = await serveOnLoopback((path, body) {
        requests.add('$path $body');
        return path == '/clock' ? '{"serverTime": 0}' : '';
      }, cleanupStatus: cleanupStatus);
      await clockControlledAt(addressOf(server)).jump(clockJump);
    }

    setUp(() => requests = []);

    test('the server cleans up after its clock has moved', () async {
      await jump(cleanupStatus: 204);

      expect(requests, ['/clock {"advanceMilliseconds":4500000}', '/cleanup ']);
    });

    test('another status than 204 fails', () async {
      await expectLater(jump(cleanupStatus: 200), throwsA(isA<DioException>()));
    });
  });
}
