import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device/device_snapshot.dart';
import 'device/simulated_device.dart';
import 'environment/simulation_bootstrap.dart';
import 'environment/simulation_environment.dart';

Future<void> converge(SimulationEnvironment environment) async {
  final simulation = await SimulationBootstrap.start(
    environment,
    apiUrls: [environment.apiUrls.first],
  );
  final user = simulation.createUser('user 1');
  final first = await simulation.createDevice('device a', user: user);
  final second = await simulation.createDevice(
    'device b',
    user: user,
    clockOffset: const Duration(seconds: 4),
  );
  await _synchronize([first, second]);

  final listId = await first.createList('Einkauf');
  await first.addItem(listId: listId, text: '2 liter milch');
  await _synchronize([first, second, first]);

  final differences = describeDifferences(
    firstName: 'a',
    first: await readDeviceSnapshot(first.database),
    secondName: 'b',
    second: await readDeviceSnapshot(second.database),
  );
  if (differences.isNotEmpty) {
    fail(['Devices a and b differ:', ...differences].join('\n'));
  }
  // Two states that both lack the list and the item would compare as equal.
  for (final device in [first, second]) {
    await _expectCreatedList(device, listId);
  }

  final accountId = second.account!.id;
  final remembered = await readDeviceSnapshot(second.database);
  await first.signOut();
  await second.restart();
  await _expectSignedOut(first);
  await _expectStillSignedIn(second, accountId, remembered);
  await _synchronize([second]);
  await _expectStillSignedIn(second, accountId, remembered);
  await _expectCreatedList(second, listId);
  for (final device in [first, second]) {
    expect(device.ledger.openCommands, isEmpty, reason: device.name);
    expect(
      simulation.book.exchanges.map((exchange) => exchange.deviceName),
      contains(device.name),
    );
  }
  simulation.guard.throwIfViolated();
}

Future<void> _expectSignedOut(SimulatedDevice device) async {
  expect(device.account, isNull, reason: device.name);
  expect(device.secureEntries, isNot(contains('session')), reason: device.name);
  expect(
    await device.database.select(device.database.shoppingLists).get(),
    isEmpty,
    reason: device.name,
  );
  device.expectNoReportedProblem();
}

Future<void> _expectStillSignedIn(
  SimulatedDevice device,
  String accountId,
  DeviceSnapshot remembered,
) async {
  expect(device.account?.id, accountId, reason: device.name);
  expect(device.secureEntries, contains('session'), reason: device.name);
  final differences = describeDifferences(
    firstName: 'before',
    first: remembered,
    secondName: 'after',
    second: await readDeviceSnapshot(device.database),
  );
  expect(differences, isEmpty, reason: device.name);
}

Future<void> _synchronize(List<SimulatedDevice> devices) async {
  for (final device in devices) {
    await device.synchronize();
    await device.expectNoNotices();
  }
}

Future<void> _expectCreatedList(SimulatedDevice device, String listId) async {
  final database = device.database;
  // The server gives every new account a first list, which is there as well.
  final lists = await (database.select(
    database.shoppingLists,
  )..where((list) => list.id.equals(listId))).get();
  expect(lists.map((list) => list.name), ['Einkauf'], reason: device.name);
  final items = await (database.select(
    database.shoppingListItems,
  )..where((item) => item.scopeId.equals(listId))).get();
  expect(
    items.map(
      (item) => (
        name: item.name,
        quantity: item.quantity,
        unit: item.unit,
        category: item.category,
        checked: item.checked,
      ),
    ),
    [
      (
        name: 'Milch',
        quantity: 2.0,
        unit: MeasurementUnit.liter.key,
        category: MarketCategory.dairy.key,
        checked: false,
      ),
    ],
    reason: device.name,
  );
  expect(
    await database.select(database.syncCommands).get(),
    isEmpty,
    reason: device.name,
  );
  device.expectNoReportedProblem();
}
