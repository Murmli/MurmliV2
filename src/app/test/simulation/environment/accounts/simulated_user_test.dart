import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/authentication.dart';
import '../../device/simulated_device.dart';
import '../../simulated_device_setup.dart';
import '../simulation_bootstrap.dart';
import '../simulation_environment.dart';
import 'simulated_user.dart';

void main() {
  late SimulationBootstrap simulation;
  late SimulatedUser firstUser;
  late SimulatedUser secondUser;
  late SimulatedDevice firstDevice;
  late SimulatedDevice secondDevice;

  setUp(() async {
    addTearDown(() => HttpOverrides.global = null);
    final address = addressOf(
      await serveOnLoopback(
        (path, _) => switch (path) {
          '/environment' => jsonEncode({
            'serverTime': simulationStart.millisecondsSinceEpoch,
          }),
          '/tokens' => jsonEncode({
            'token': jsonWebTokenIssuedAt(simulationStart),
          }),
          '/v1/sync' => syncResponseWith([]),
          _ => jsonEncode({'id': accountId}),
        },
      ),
    );
    simulation = await SimulationBootstrap.start(
      SimulationEnvironment(apiUrls: [address], controlUrl: address),
      apiUrls: [address],
    );
    firstUser = simulation.createUser('user 1');
    secondUser = simulation.createUser('user 2');
    firstDevice = await simulation.createDevice('device a', user: firstUser);
    secondDevice = await simulation.createDevice('device b', user: secondUser);
  });

  test('every exchange names the user of its device', () async {
    await firstDevice.synchronize();
    await secondDevice.synchronize();

    expect(
      [
        for (final exchange in simulation.book.exchanges)
          (exchange.deviceName, exchange.userName),
      ],
      [('device a', 'user 1'), ('device b', 'user 2')],
    );
  });

  test('replacing the account of one user leaves the session and the subject '
      'of the other alone', () async {
    final formerSubject = firstUser.subject;
    final otherSubject = secondUser.subject;

    simulation.replaceDeletedAccount(firstUser);
    await firstDevice.restartAfterAccountDeletion();
    await secondDevice.restart();

    expect(firstUser.subject, isNot(formerSubject));
    expect(firstDevice.account, isNull);
    expect(secondUser.subject, otherSubject);
    expect(secondDevice.account, isNotNull);
  });
}
