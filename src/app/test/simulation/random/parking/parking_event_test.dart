import 'dart:convert';

import 'package:app/app/features/settings/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/simulated_device.dart';
import '../../device/writing/rights_server.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../environment/simulation_environment.dart';
import '../../simulated_device_setup.dart';
import '../device_actions.dart';
import '../occurrence_counts.dart';
import 'parking_event.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RightsServer server;
  late SimulationBootstrap simulation;
  late SimulatedDevice device;
  late List<String> protocol;

  setUp(() async {
    final controlUrl = addressOf(
      await serveOnLoopback(
        (_, _) =>
            jsonEncode({'serverTime': simulationStart.millisecondsSinceEpoch}),
      ),
    );
    simulation = await SimulationBootstrap.start(
      SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
      apiUrls: [unusedAddress],
    );
    server = RightsServer()
      ..putSettings(language: 'system', sendErrorReports: true);
    device = await server.bootDeviceWith(simulation.guard);
    protocol = [];
  });

  Future<void> prepare() => ParkingEvent(
    (device: 0, target: 0, failures: 0, restart: 0, processed: 1),
    simulation: simulation,
    devices: [device],
    actions: DeviceActions(simulation),
    origin: 'step 1',
    protocol: protocol,
    counts: OccurrenceCounts(ParkingEffect.values),
    checkDevice: (_) async {},
  ).prepare();

  const transferNote =
      'step 1, device a: send the settings the device kept to itself';

  test('prepare_DeviceKeptASetting_SendsItBeforeTheNewCommand', () async {
    server.mayWrite = false;
    await device.synchronize();
    await device.setLanguage(AppLanguage.english);
    server.mayWrite = true;

    await prepare();

    expect(protocol, contains(transferNote));
    expect(device.ledger.openCommands.single.dataType, 'shoppingList');
  });

  test('prepare_NothingKept_NeedsNoFurtherRound', () async {
    await device.setLanguage(AppLanguage.english);

    await prepare();

    expect(protocol, isNot(contains(transferNote)));
  });
}
