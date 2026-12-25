import 'dart:io';

import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'device/device_snapshot.dart';
import 'device/simulated_device.dart';
import 'environment/fake_auth.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'recording/sync_book.dart';

Future<void> converge(SimulationEnvironment environment) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final guard = LoopbackGuard();
  // Also replaces the override of the binding, which answers 400 to everything.
  HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());

  final endpoints = ProviderContainer.test(
    overrides: [flavorProvider.overrideWithValue(Flavor.local)],
  ).read(appEndpointsProvider);
  final auth = FakeAuth(
    origin: endpoints.auth,
    issueToken: environment.issueToken,
    guard: guard,
  );
  final clock = SimulationClock(
    environment,
    now: await environment.readServerTime(),
  );
  final book = SyncBook();
  final first = SimulatedDevice(
    name: 'device a',
    apiTarget: environment.apiUrls.first,
    auth: auth,
    clock: clock,
    clockOffset: Duration.zero,
    guard: guard,
    book: book,
  );
  final second = SimulatedDevice(
    name: 'device b',
    apiTarget: environment.apiUrls.first,
    auth: auth,
    clock: clock,
    clockOffset: const Duration(seconds: 4),
    guard: guard,
    book: book,
  );
  // A new user per run, because the database of the environment outlives runs.
  final email = 'simulation-${newUuid()}@example.test';
  for (final device in [first, second]) {
    await device.boot();
    addTearDown(device.close);
    await device.signIn(email);
    await device.settle();
  }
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
      book.exchanges.map((exchange) => exchange.deviceName),
      contains(device.name),
    );
  }
  guard.throwIfViolated();
}

Future<void> _expectSignedOut(SimulatedDevice device) async {
  expect(device.account, isNull, reason: device.name);
  expect(device.secureEntries, isNot(contains('session')), reason: device.name);
  expect(
    await device.database.select(device.database.shoppingLists).get(),
    isEmpty,
    reason: device.name,
  );
  _expectNoReportedProblem(device);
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

void _expectNoReportedProblem(SimulatedDevice device) {
  expect(
    device.crashReporter.calls.where((call) => call.startsWith('problem ')),
    isEmpty,
    reason: device.name,
  );
}

Future<void> _synchronize(List<SimulatedDevice> devices) async {
  for (final device in devices) {
    await device.completeRound();
    await device.settle();
    await _expectNoNotices(device);
  }
}

/// A notice tells of a change that was lost, which leaves equal states behind.
Future<void> _expectNoNotices(SimulatedDevice device) async {
  final notices = await device.database
      .select(device.database.syncNotices)
      .get();
  if (notices.isNotEmpty) {
    fail(
      '${device.name}: sync notices '
      '${notices.map((notice) => notice.toJson()).join(', ')}',
    );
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
  _expectNoReportedProblem(device);
}
