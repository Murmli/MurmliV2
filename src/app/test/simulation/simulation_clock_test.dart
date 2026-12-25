import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/time/clock_provider.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device/simulated_device.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_clock.dart';
import 'simulated_device_setup.dart';

typedef _ReceivedRequest = ({String method, String path, Object? body});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late List<_ReceivedRequest> requests;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    requests = [];
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  Future<SimulationClock> clockAnsweredWith(Object answer) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      requests.add((
        method: request.method,
        path: request.uri.path,
        body: jsonDecode(await utf8.decodeStream(request)),
      ));
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(answer));
      await request.response.close();
    });
    return clockControlledAt(
      Uri.parse('http://${server.address.address}:${server.port}'),
    );
  }

  DateTime timeOn(SimulatedDevice device) => device.incarnation.run(
    () => device.incarnation.container.read(appClockProvider).now(),
  );

  test('advancing the clock moves every booted device to the time the server '
      'answers plus its own offset', () async {
    final answeredTime = simulationStart.add(const Duration(seconds: 7));
    final clock = await clockAnsweredWith({
      'serverTime': answeredTime.millisecondsSinceEpoch,
    });
    const offset = Duration(seconds: 4);
    final punctual = await bootDevice(guard: guard, clock: clock);
    final fast = await bootDevice(
      guard: guard,
      name: 'device b',
      clock: clock,
      clockOffset: offset,
    );
    expect(timeOn(punctual), simulationStart);
    expect(timeOn(fast), simulationStart.add(offset));

    await clock.advance(const Duration(seconds: 5));

    expect(timeOn(punctual), answeredTime);
    expect(timeOn(fast), answeredTime.add(offset));
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/clock');
    expect(request.body, {'advanceMilliseconds': 5000});
  });

  test('moving the clock sets every booted device to the time the server '
      'answers plus its own offset', () async {
    final answeredTime = simulationStart.subtract(const Duration(minutes: 3));
    final clock = await clockAnsweredWith({
      'serverTime': answeredTime.millisecondsSinceEpoch,
    });
    const offset = Duration(seconds: 4);
    final fast = await bootDevice(
      guard: guard,
      clock: clock,
      clockOffset: offset,
    );
    final requestedTime = simulationStart.subtract(const Duration(minutes: 5));

    await clock.moveTo(requestedTime);

    expect(timeOn(fast), answeredTime.add(offset));
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/clock');
    expect(request.body, {
      'setUnixMilliseconds': requestedTime.millisecondsSinceEpoch,
    });
  });

  test('advancing the clock fails and keeps the time when the answer carries '
      'no server time', () async {
    final clock = await clockAnsweredWith(const <String, Object>{});

    await expectLater(
      clock.advance(const Duration(seconds: 5)),
      throwsA(
        isA<FormatException>().having(
          (exception) => exception.message,
          'message',
          'The response carries no server time.',
        ),
      ),
    );

    expect(clock.now, simulationStart);
  });
}
