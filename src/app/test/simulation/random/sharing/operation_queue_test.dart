import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../simulated_device_setup.dart';
import 'operation_queue.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(prepareDevicePlatform);

  test('run_OperationsOfTwoDevices_FollowOneAnother', () async {
    final guard = installLoopbackGuard();
    final first = await bootDevice(guard: guard);
    final second = await bootDevice(guard: guard);
    final operations = OperationQueue();
    final events = <String>[];
    final release = Completer<void>();

    final firstEnd = operations.run(first, () async {
      events.add('first begins');
      await release.future;
      events.add('first ends');
    });
    final secondEnd = operations.run(second, () async => events.add('second'));
    await pumpEventQueue();
    expect(events, ['first begins']);
    release.complete();
    await Future.wait([firstEnd, secondEnd]);

    expect(events, ['first begins', 'first ends', 'second']);
  });

  test('run_FailedOperation_ReportsItAndLetsTheNextRun', () async {
    final device = await bootDevice(guard: installLoopbackGuard());
    final operations = OperationQueue();

    final failed = expectLater(
      operations.run<void>(device, () async => fail('operation')),
      throwsA(isA<TestFailure>()),
    );
    final next = operations.run(device, () async => 'next');

    await failed;
    expect(await next, 'next');
  });
}
