import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device/simulated_device.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'simulated_device_setup.dart';

const _storage = FlutterSecureStorage();
const _key = 'session';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  group('RoutedSecureStorage', () {
    late SimulatedDevice first;
    late SimulatedDevice second;

    setUp(() async {
      final guard = LoopbackGuard();
      first = await bootDevice(guard: guard);
      second = await bootDevice(guard: guard, name: 'device b');
    });

    Future<String?> read(SimulatedDevice device) =>
        device.incarnation.run(() => _storage.read(key: _key));

    Future<void> write(SimulatedDevice device, String value) =>
        device.incarnation.run(() => _storage.write(key: _key, value: value));

    test(
      'an entry written by one device is invisible to another device',
      () async {
        await write(first, 'first session');

        expect(await read(second), isNull);
        await write(second, 'second session');
        expect(await read(first), 'first session');
      },
    );

    test('deleting all entries of one device leaves the other\'s', () async {
      await write(first, 'first session');
      await write(second, 'second session');

      await first.incarnation.run(_storage.deleteAll);

      expect(await read(first), isNull);
      expect(await read(second), 'second session');
    });

    test('an access outside a device throws a StateError', () async {
      await expectLater(
        _storage.read(key: _key),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Secure storage was used outside a simulated device',
          ),
        ),
      );
    });
  });
}
