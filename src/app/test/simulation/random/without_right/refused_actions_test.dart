import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../device/simulated_device.dart';
import '../../device/writing/rights_server.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../environment/simulation_environment.dart';
import '../../simulated_device_setup.dart';
import '../device_actions.dart';
import '../random_step.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RightsServer server;
  late SimulatedDevice device;
  late DeviceActions actions;

  setUp(() async {
    final controlUrl = addressOf(
      await serveOnLoopback(
        (_, _) =>
            jsonEncode({'serverTime': simulationStart.millisecondsSinceEpoch}),
      ),
    );
    final simulation = await SimulationBootstrap.start(
      SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
      apiUrls: [unusedAddress],
    );
    server = RightsServer();
    device = await server.bootDeviceWith(simulation.guard);
    actions = DeviceActions(simulation);
    await actions.registerFirstList(device);
  });

  Future<void> take(RandomAction kind) async {
    for (var action = 0; ; action++) {
      final planned = await actions.plan(device, (
        device: 0,
        clockAdvance: Duration.zero,
        action: action,
        target: 0,
        content: 1,
      ), null);
      if (planned.kind == kind) {
        await planned.run();
        return;
      }
    }
  }

  Future<void> loseRight() async {
    server.mayWrite = false;
    await device.synchronize();
  }

  test('every refused action leaves the device as it was', () async {
    await take(RandomAction.addItem);
    await take(RandomAction.createNote);
    await take(RandomAction.checkHeld);
    await device.sendToBackground();
    await take(RandomAction.addItem);
    await device.synchronize();
    await loseRight();
    final before = await readLocalData(device.database);
    const kinds = [
      RandomAction.createList,
      RandomAction.renameList,
      RandomAction.addItem,
      RandomAction.editItem,
      RandomAction.takeBackCheck,
      RandomAction.setChecked,
      RandomAction.checkHeld,
      RandomAction.deleteItem,
      RandomAction.deleteItemHeld,
      RandomAction.deleteCheckedItems,
      RandomAction.clearList,
      RandomAction.changeCategoryOrder,
      RandomAction.createNote,
      RandomAction.changeNoteTitle,
      RandomAction.changeNoteStyle,
      RandomAction.deleteNote,
    ];

    for (final kind in kinds) {
      await take(kind);
    }

    expect(await readLocalData(device.database), before);
    expect(device.changes.refusedChangeCount, kinds.length - 1);
    expect(device.changes.refusedUndoCount, 1);
    expect(actions.listIds, [RightsServer.listId]);

    await take(RandomAction.resetCategoryOrder);
    await take(RandomAction.setLanguage);
    await take(RandomAction.setSendErrorReports);
    await take(RandomAction.deleteList);
    expect(device.changes.refusedChangeCount, kinds.length - 1);
  });

  test('a refused undo ends the offer', () async {
    await take(RandomAction.addItem);
    await device.synchronize();
    await take(RandomAction.deleteItemHeld);
    await device.sendToBackground();
    await loseRight();

    await take(RandomAction.undoDeletion);

    expect(device.changes.refusedUndoCount, 1);
    expect(device.undo.deletions.itemsBefore, isEmpty);
  });

  test('a list created after a refused one is known', () async {
    await loseRight();
    await take(RandomAction.createList);
    server.mayWrite = true;
    await device.synchronize();

    final listId = await actions.createList(device);

    expect(actions.listIds, [RightsServer.listId, listId]);
  });
}
