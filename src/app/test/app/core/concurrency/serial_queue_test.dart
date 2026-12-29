import 'dart:async';

import 'package:app/app/core/concurrency/serial_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('operations run one after the other in the order added', () async {
    final queue = SerialQueue();
    final firstMayEnd = Completer<void>();
    final events = <String>[];

    final first = queue.add(() async {
      events.add('first started');
      await firstMayEnd.future;
      events.add('first ended');
    });
    final second = queue.add(() async => events.add('second started'));
    await pumpEventQueue();
    expect(events, ['first started']);

    firstMayEnd.complete();
    await Future.wait([first, second]);
    expect(events, ['first started', 'first ended', 'second started']);
  });

  test(
    'a failed operation reports its error to its caller and does not stop the '
    'next',
    () async {
      final queue = SerialQueue();

      final failed = queue.add<void>(() async => throw StateError('failed'));
      final next = queue.add(() async => 'next');

      await expectLater(failed, throwsStateError);
      expect(await next, 'next');
    },
  );

  test('idle completes after a failed operation', () async {
    final queue = SerialQueue();

    final failed = queue.add<void>(() async => throw StateError('failed'));

    await Future.wait([
      expectLater(failed, throwsStateError),
      expectLater(queue.idle, completes),
    ]);
  });
}
