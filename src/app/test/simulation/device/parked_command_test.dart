import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/authentication.dart';
import '../checks/device_observation.dart';
import '../checks/recorded_exchanges.dart';
import '../checks/rules/problem_rule.dart';
import '../environment/loopback_guard.dart';
import '../environment/network_fault.dart';
import '../environment/routed_secure_storage.dart';
import '../simulated_device_setup.dart';
import 'simulated_device.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late List<Json> requests;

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

  /// A device whose new list still waits to be sent.
  Future<SimulatedDevice> deviceWithQueuedList() async {
    final server = CommandServer();
    var now = simulationStart;
    final address = addressOf(
      await serveOnLoopback((path, body) {
        switch (path) {
          case '/v1/sync':
            requests.add(jsonDecode(body) as Json);
            return server.process(body);
          case '/clock':
            final advance = jsonDecode(body) as Json;
            now = now.add(
              Duration(milliseconds: advance['advanceMilliseconds']! as int),
            );
            return jsonEncode({'serverTime': now.millisecondsSinceEpoch});
          default:
            return jsonEncode({'id': accountId});
        }
      }),
    );
    final device = await bootDevice(
      guard: guard,
      apiUrls: [address],
      clock: clockControlledAt(address),
    );
    await device.signIn(signInEmail);
    await device.synchronize();
    await device.createList('Einkauf');
    return device;
  }

  Future<void> failCommand(SimulatedDevice device, {required int times}) async {
    const fault = NetworkFault.commandFailed;
    for (var failure = 0; failure < times; failure++) {
      expect(await device.synchronize(fault: (fault: fault, target: 0)), fault);
    }
  }

  for (final (failuresAtFirst, failuresAfterHour) in [(1, 3), (5, 1)]) {
    for (final restarts in [true, false]) {
      test('a command that failed $failuresAtFirst times, once after 59 '
          'minutes and $failuresAfterHour times after an hour is parked only '
          'by the last failure'
          '${restarts ? ', also with a restart after the first failures and '
                    'one after parking' : ''}', () async {
        final device = await deviceWithQueuedList();
        final command = device.ledger.openCommands.single;
        device.armedFault.liftLimitOf(command.id);

        await failCommand(device, times: failuresAtFirst);
        if (restarts) {
          await device.restart();
        }
        await device.clock.advance(const Duration(minutes: 59));
        await failCommand(device, times: 1);
        expect(device.ledger.openCommands.single.id, command.id);
        expect((await observeDevice(device)).notices, isEmpty);

        await device.clock.advance(const Duration(minutes: 1));
        await failCommand(device, times: failuresAfterHour - 1);
        expect(device.ledger.openCommands.single.id, command.id);

        await failCommand(device, times: 1);
        expect(device.ledger.openCommands, isEmpty);
        expect(device.book.parkedCommandsOf(device.name).single.id, command.id);
        if (restarts) {
          await device.restart();
        }
        requests.clear();
        await device.synchronize();

        expect(requests.single['token'], isNull);
        expect(requests.single['commands'], isEmpty);
        final observation = await observeDevice(device);
        final notice = observation.notices.single;
        expect(
          (notice.kind, notice.commandKind, notice.recordId, notice.reason),
          ('parkedCommand', 'create', command.recordId, null),
        );
        expect(observation.problems, hasLength(1));
        expect(checkProblems(observation), isEmpty);
      });
    }
  }
}
