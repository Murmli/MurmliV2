import 'dart:convert';

import 'package:app/app/core/build_mode/debug_build_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporting_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';

Map<String, Object?> _settingsRecord({
  String? language,
  bool? sendErrorReports,
}) => {
  'dataType': 'accountSettings',
  'id': personalScopeId,
  'fields': {'language': language, 'sendErrorReports': sendErrorReports},
};

void main() {
  late SyncTestHarness harness;

  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  Future<void> startDevice({
    AppLanguage language = AppLanguage.system,
    bool? sendsErrorReports,
  }) async {
    await LocaleSettings.setLocale(AppLocale.de);
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountSettingsDataType()],
      storedPreferences: {
        PreferenceKeys.appLanguage: language.name,
        PreferenceKeys.crashReportingEnabled: ?sendsErrorReports,
      },
      overrides: [
        flavorProvider.overrideWithValue(Flavor.development),
        debugBuildProvider.overrideWithValue(false),
      ],
    );
    await harness.container.read(crashReportingProvider.notifier).start();
    harness.container.read(accountSettingsSyncProvider);
  }

  AccountSettingsSync sync() =>
      harness.container.read(accountSettingsSyncProvider.notifier);

  AppLanguage deviceLanguage() =>
      harness.container.read(selectedAppLanguageProvider);

  bool deviceSendsErrorReports() =>
      harness.container.read(crashReportingProvider);

  bool? storedErrorReportsChoice() => harness.container
      .read(sharedPreferencesProvider)
      .getBool(PreferenceKeys.crashReportingEnabled);

  Future<List<List<Object?>>> queuedCommands() async => [
    for (final command in await harness.readCommands())
      [command.kind, jsonDecode(command.fields!)],
  ];

  Future<void> completeFirstRoundWith(Map<String, Object?>? record) async {
    await harness.completeFirstRound(records: [?record]);
    await pumpEventQueue();
  }

  Future<void> receiveFromServer(
    Map<String, Object?> record, {
    bool applyingSentCommands = true,
  }) async {
    harness.server.answer(
      (requestBody) => harness.response(
        token: 'next-token',
        results: [
          if (applyingSentCommands)
            for (final commandId in sentCommandIds(requestBody))
              commandResult(commandId, 'applied'),
        ],
        scopes: [
          scopeBlock(personalScopeId, records: [record]),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
    await pumpEventQueue();
  }

  test('the language of the account applies on the device after the first '
      'sync', () async {
    await startDevice();

    await completeFirstRoundWith(_settingsRecord(language: 'english'));

    expect(deviceLanguage(), AppLanguage.english);
    expect(LocaleSettings.currentLocale, AppLocale.en);
  });

  test('an account without a language takes german from the device', () async {
    await startDevice(language: AppLanguage.german);

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: true));

    expect(await queuedCommands(), [
      [
        'setFields',
        {'language': 'german'},
      ],
    ]);
  });

  test('an account without a language does not take system from the '
      'device', () async {
    await startDevice();

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: true));

    expect(await queuedCommands(), isEmpty);
    expect(deviceLanguage(), AppLanguage.system);
  });

  test('a device with error reports off switches them off in the account and '
      'never starts the reporter', () async {
    await startDevice(sendsErrorReports: false);

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: true));

    expect(await queuedCommands(), [
      [
        'setFields',
        {'sendErrorReports': false},
      ],
    ]);
    expect(deviceSendsErrorReports(), isFalse);
    expect(harness.crashReporter.calls, isNot(contains(startsWith('start'))));
  });

  test('a device without a choice takes on from the account and leaves the '
      'account untouched', () async {
    await startDevice();

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: true));

    expect(await queuedCommands(), isEmpty);
    expect(deviceSendsErrorReports(), isTrue);
    expect(storedErrorReportsChoice(), isTrue);
    expect(harness.crashReporter.calls, contains('start development'));
  });

  test('a device without a choice stores off from the account', () async {
    await startDevice();

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: false));

    expect(await queuedCommands(), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isFalse);
  });

  test('a device without a choice and an account without a value stay without '
      'one', () async {
    await startDevice();

    await completeFirstRoundWith(_settingsRecord(language: 'english'));

    expect(deviceLanguage(), AppLanguage.english);
    expect(await queuedCommands(), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isNull);
  });

  test('a device with error reports on takes off from the account', () async {
    await startDevice(sendsErrorReports: true);

    await completeFirstRoundWith(_settingsRecord(sendErrorReports: false));

    expect(await queuedCommands(), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isFalse);
    expect(harness.crashReporter.calls.last, 'stop');
  });

  test('changes of another device arrive and apply on this device', () async {
    await startDevice();
    await completeFirstRoundWith(
      _settingsRecord(language: 'english', sendErrorReports: true),
    );

    await receiveFromServer(
      _settingsRecord(language: 'german', sendErrorReports: false),
    );

    expect(deviceLanguage(), AppLanguage.german);
    expect(LocaleSettings.currentLocale, AppLocale.de);
    expect(deviceSendsErrorReports(), isFalse);
  });

  test('a setting changed here and another changed on another device are both '
      'kept', () async {
    await startDevice();
    await completeFirstRoundWith(
      _settingsRecord(language: 'english', sendErrorReports: true),
    );

    await sync().setLanguage(AppLanguage.german);
    await receiveFromServer(
      _settingsRecord(language: 'english', sendErrorReports: false),
      applyingSentCommands: false,
    );

    expect(deviceLanguage(), AppLanguage.german);
    expect(deviceSendsErrorReports(), isFalse);
    expect(await queuedCommands(), [
      [
        'setFields',
        {'language': 'german'},
      ],
    ]);
  });

  test('a change before the first sync changes only the device', () async {
    await startDevice(sendsErrorReports: true);

    await sync().setLanguage(AppLanguage.english);
    await sync().setSendErrorReports(false);

    expect(deviceLanguage(), AppLanguage.english);
    expect(deviceSendsErrorReports(), isFalse);
    expect(await queuedCommands(), isEmpty);
  });

  test('a change after the first sync goes into the account', () async {
    await startDevice();
    await completeFirstRoundWith(
      _settingsRecord(language: 'english', sendErrorReports: true),
    );

    await sync().setSendErrorReports(false);

    expect(deviceSendsErrorReports(), isFalse);
    expect(await queuedCommands(), [
      [
        'setFields',
        {'sendErrorReports': false},
      ],
    ]);
  });

  test('after sign-out the device keeps the values of the account', () async {
    await startDevice();
    await completeFirstRoundWith(
      _settingsRecord(language: 'english', sendErrorReports: true),
    );

    await harness.core.adoptAccount(null);
    await pumpEventQueue();

    expect(deviceLanguage(), AppLanguage.english);
    expect(deviceSendsErrorReports(), isTrue);
  });

  test('a change right after a change of the account arrived is not '
      'undone', () async {
    await startDevice();
    await completeFirstRoundWith(
      _settingsRecord(language: 'english', sendErrorReports: true),
    );
    harness.server.answer(
      (_) => harness.response(
        token: 'next-token',
        scopes: [
          scopeBlock(
            personalScopeId,
            records: [
              _settingsRecord(language: 'system', sendErrorReports: true),
            ],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);

    await sync().setLanguage(AppLanguage.german);
    await pumpEventQueue();

    expect(deviceLanguage(), AppLanguage.german);
    expect(await queuedCommands(), [
      [
        'setFields',
        {'language': 'german'},
      ],
    ]);
  });
}
