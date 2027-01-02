import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/failure_matcher.dart';
import '../../checks/recorded_exchanges.dart';
import '../../environment/network_fault.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../simulated_device_setup.dart';
import '../device_snapshot.dart';
import '../simulated_device.dart';
import 'rejected_settings_rule.dart';
import 'rights_server.dart';

const _english = {'language': 'english'};
const _german = {'language': 'german'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the app', () {
    late RightsServer server;
    late SimulatedDevice device;

    setUpAll(prepareDevicePlatform);

    setUp(() async {
      final guard = installLoopbackGuard();
      server = RightsServer()
        ..putSettings(language: 'system', sendErrorReports: true);
      device = await server.bootDeviceWith(guard);
    });

    Future<Object?> accountLanguage() async =>
        (await device.database
                .select(device.database.accountSettings)
                .getSingle())
            .language;

    Future<SettingsOverrides> overrides() =>
        readSettingsOverrides(device.database);

    Future<void> synchronizeWith(NetworkFault fault, {int target = 0}) async =>
        expect(
          await device.synchronize(fault: (fault: fault, target: target)),
          fault,
        );

    test('keeps a rejected setting until the account may write', () async {
      await device.setLanguage(AppLanguage.english);
      server.mayWrite = false;
      await device.synchronize();
      expect(await overrides(), _english);
      expect(await accountLanguage(), 'system');

      server.mayWrite = true;
      await device.synchronize();
      expect(await overrides(), isEmpty);
      expect(await accountLanguage(), 'english');
      expect(device.ledger.openCommands, hasLength(1));
    });

    test(
      'keeps nothing if a repeated rejection comes with the right',
      () async {
        await device.setLanguage(AppLanguage.english);
        server.mayWrite = false;
        await synchronizeWith(NetworkFault.answerLost);
        server.mayWrite = true;
        await device.synchronize();

        expect(await overrides(), isEmpty);
        expect(await accountLanguage(), 'english');
      },
    );

    test('keeps a rejected setting only if no later command waits', () async {
      await device.setLanguage(AppLanguage.english);
      await device.setLanguage(AppLanguage.german);
      server.mayWrite = false;
      await synchronizeWith(NetworkFault.commandFailed, target: 1);
      expect(await overrides(), isEmpty);

      await device.synchronize();
      expect(await overrides(), _german);
    });

    test('keeps what was set after the rejected command', () async {
      await device.setLanguage(AppLanguage.english);
      server.mayWrite = false;
      await synchronizeWith(NetworkFault.commandFailed);
      expect(await device.setLanguage(AppLanguage.german), isFalse);

      await device.synchronize();
      expect(await overrides(), _german);
    });

    test('is reported as soon as it settles with a value it may not '
        'keep', () async {
      await device.database
          .into(device.database.accountSettingsOverrides)
          .insert(
            AccountSettingsOverridesCompanion.insert(
              id: const .new(1),
              language: const .new('english'),
            ),
          );
      await device.database.customStatement(
        'CREATE TRIGGER keep BEFORE DELETE ON account_settings_overrides '
        'BEGIN SELECT RAISE(IGNORE); END',
      );

      await expectLater(
        device.settle(),
        reports(['still keeps {language: english}']),
      );
      await device.database.customStatement('DROP TRIGGER keep');
      await device.database
          .delete(device.database.accountSettingsOverrides)
          .go();
    });
  });

  group('the rule', () {
    late ExchangeRecorder recorder;
    late RejectedSettingsRule rule;

    setUp(() {
      recorder = ExchangeRecorder();
      rule = RejectedSettingsRule(deviceName: 'device a', book: recorder.book);
    });

    void queue(List<(String, Json)> commands) => rule.noteQueue([
      for (final (index, (id, fields)) in commands.indexed)
        SyncCommand(
          id: id,
          sequence: index,
          kind: 'setFields',
          scopeId: personalScopeId,
          dataType: 'accountSettings',
          recordId: personalScopeId,
          fields: jsonEncode(fields),
          time: 1000,
          failedAttempts: 0,
        ),
    ]);

    Json commandOf(String id, Json fields) => {
      'id': id,
      'kind': 'setFields',
      'scopeId': personalScopeId,
      'dataType': 'accountSettings',
      'recordId': personalScopeId,
      'time': 1000,
      'fields': fields,
    };

    void reject(
      String id,
      Json fields, {
      String reason = 'accountMayNotWrite',
      String deviceName = 'device a',
      bool isReceived = true,
      bool mayWrite = false,
    }) => recorder.record(
      deviceName: deviceName,
      isReceived: isReceived,
      commands: [commandOf(id, fields)],
      results: [resultOf(commandOf(id, fields), 'rejected', reason: reason)],
      scopes: [
        personalBlock(access: mayWrite ? fullAccountAccess : withoutWriting),
      ],
    );

    List<String> check(SettingsOverrides overrides, {bool? mayWrite = false}) =>
        rule.check(overrides: overrides, mayWrite: mayWrite);

    test('reports a rejected setting the device lost', () {
      queue([('first', _english)]);
      reject('first', _english);

      expect(check(const {}), [contains('instead of english')]);
    });

    test('reports a rejected setting over a newer one of the device', () {
      queue([('first', _english)]);
      check(_german);
      reject('first', _english);

      expect(check(_english), [contains('instead of german')]);
    });

    test('reports a rejected setting although a later command waits', () {
      queue([('first', _english), ('second', _german)]);
      reject('first', _english);

      expect(check(_english), [contains('keeps language english')]);
    });

    test('a later command for another setting changes nothing', () {
      queue([
        ('first', _english),
        ('second', {'sendErrorReports': false}),
      ]);
      reject('first', _english);

      expect(check(_english), isEmpty);
    });

    test('a later command that already ended changes nothing', () {
      queue([('first', _english), ('second', _german)]);
      recorder.record(commands: [commandOf('second', _german)]);
      reject('first', _english);

      expect(check(_english), isEmpty);
    });

    test('reports a setting kept after a rejection for another reason', () {
      queue([('first', _english)]);
      reject('first', _english, reason: 'tooOld');

      expect(check(_english), [contains('keeps language english')]);
    });

    test('reports a kept setting that disappears without a rejection', () {
      check(_english);

      expect(check(const {}), [contains('no longer keeps language english')]);
    });

    test('accepts another value chosen for a kept setting', () {
      check(_english);

      expect(check(_german), isEmpty);
    });

    test('reports every value of a device that may write', () {
      expect(check(_english, mayWrite: true), [contains('still keeps')]);
      expect(check(_english, mayWrite: null), isEmpty);
    });

    test('does not judge after the right came and went again', () {
      queue([('first', _english)]);
      reject('first', _english, mayWrite: true);
      reject('other', const {});

      expect(check(const {}), isEmpty);
    });

    test('ignores lost answers and other devices', () {
      queue([('first', _english)]);
      reject('first', _english, isReceived: false);
      reject('other', _english, deviceName: 'device b');

      expect(check(const {}), isEmpty);
    });

    test('counts a value the device kept and the app then queued', () {
      check(_english);
      check(_english);
      queue([('transferred', _english)]);
      check(const {}, mayWrite: true);
      check(const {}, mayWrite: true);

      expect((rule.keptCount, rule.transferredCount), (1, 1));
    });

    test('does not count a kept value the app dropped as transferred', () {
      queue([('first', _english)]);
      check(const {}, mayWrite: true);
      reject('first', _english);
      check(_english);
      queue([('first', _english), ('other', _german)]);
      check(const {}, mayWrite: true);

      expect((rule.keptCount, rule.transferredCount), (1, 0));
    });

    test('forgets the values of the former account', () {
      check(_german);
      rule.forgetAccount();
      queue([('first', _english)]);
      reject('first', _english);

      expect(check(_english), isEmpty);
    });
  });
}
