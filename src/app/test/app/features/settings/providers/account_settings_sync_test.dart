import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/build_mode/debug_build_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporting_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/providers/account_settings_repository.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../core/sync/sync_test_setup.dart';
import 'account_settings_test_setup.dart';

void main() {
  late SyncTestHarness harness;

  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  Future<void> startDevice({
    AppLanguage language = AppLanguage.system,
    bool? sendsErrorReports,
    AppDatabase? database,
  }) async {
    await LocaleSettings.setLocale(AppLocale.de);
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountSettingsDataType(), AccountStatusDataType()],
      database: database,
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
    harness.container.listen(accountSettingsSyncProvider, (_, _) {});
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

  /// Starts the app again on the same database. The preferences hold the
  /// current values of the device unless others are given.
  Future<void> restartDevice({
    AppLanguage? language,
    bool? sendsErrorReports,
  }) async {
    await pumpEventQueue();
    final previous = harness;
    final storedLanguage = language ?? deviceLanguage();
    final storedChoice = sendsErrorReports ?? storedErrorReportsChoice();
    previous.container.dispose();
    await startDevice(
      language: storedLanguage,
      sendsErrorReports: storedChoice,
      database: previous.database,
    );
    await pumpEventQueue();
  }

  Future<void> completeFirstRoundWith(
    Map<String, Object?>? record, {
    AccountStatus? status,
  }) async {
    await harness.completeFirstRound(
      records: [?record, if (status != null) accountStatusRecord(status)],
    );
    await pumpEventQueue();
  }

  /// Runs a round that answers every sent command with [commandStatus].
  Future<void> syncWith({
    AccountStatus? status,
    Map<String, Object?>? settings,
    String commandStatus = 'applied',
    String? reason,
  }) async {
    harness.server.answer(
      (requestBody) => harness.response(
        token: 'next-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, commandStatus, reason: reason),
        ],
        scopes: [
          scopeBlock(
            personalScopeId,
            records: [
              ?settings,
              if (status != null) accountStatusRecord(status),
            ],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), isA<SyncRoundCompleted>());
    await pumpEventQueue();
  }

  Future<void> rejectSentCommands({
    AccountStatus? status,
    Map<String, Object?>? settings,
  }) => syncWith(
    status: status,
    settings: settings,
    commandStatus: 'rejected',
    reason: 'accountMayNotWrite',
  );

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

    await completeFirstRoundWith(accountSettingsRecord(language: 'english'));

    expect(deviceLanguage(), AppLanguage.english);
    expect(LocaleSettings.currentLocale, AppLocale.en);
  });

  test('an account without a language takes german from the device', () async {
    await startDevice(language: AppLanguage.german);

    await completeFirstRoundWith(accountSettingsRecord(sendErrorReports: true));

    expect(await queuedCommands(harness), [
      [
        'setFields',
        {'language': 'german'},
      ],
    ]);
  });

  test('an account without a language does not take system from the '
      'device', () async {
    await startDevice();

    await completeFirstRoundWith(accountSettingsRecord(sendErrorReports: true));

    expect(await queuedCommands(harness), isEmpty);
    expect(deviceLanguage(), AppLanguage.system);
  });

  test('a device with error reports off switches them off in the account and '
      'never starts the reporter', () async {
    await startDevice(sendsErrorReports: false);

    await completeFirstRoundWith(accountSettingsRecord(sendErrorReports: true));

    expect(await queuedCommands(harness), [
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

    await completeFirstRoundWith(accountSettingsRecord(sendErrorReports: true));

    expect(await queuedCommands(harness), isEmpty);
    expect(deviceSendsErrorReports(), isTrue);
    expect(storedErrorReportsChoice(), isTrue);
    expect(harness.crashReporter.calls, contains('start development'));
  });

  test('a device without a choice stores off from the account', () async {
    await startDevice();

    await completeFirstRoundWith(
      accountSettingsRecord(sendErrorReports: false),
    );

    expect(await queuedCommands(harness), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isFalse);
  });

  test('a device without a choice and an account without a value stay without '
      'one', () async {
    await startDevice();

    await completeFirstRoundWith(accountSettingsRecord(language: 'english'));

    expect(deviceLanguage(), AppLanguage.english);
    expect(await queuedCommands(harness), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isNull);
  });

  test('a device with error reports on takes off from the account', () async {
    await startDevice(sendsErrorReports: true);

    await completeFirstRoundWith(
      accountSettingsRecord(sendErrorReports: false),
    );

    expect(await queuedCommands(harness), isEmpty);
    expect(deviceSendsErrorReports(), isFalse);
    expect(storedErrorReportsChoice(), isFalse);
    expect(harness.crashReporter.calls.last, 'stop');
  });

  test('changes of another device arrive and apply on this device', () async {
    await startDevice();
    await completeFirstRoundWith(
      accountSettingsRecord(language: 'english', sendErrorReports: true),
    );

    await receiveFromServer(
      accountSettingsRecord(language: 'german', sendErrorReports: false),
    );

    expect(deviceLanguage(), AppLanguage.german);
    expect(LocaleSettings.currentLocale, AppLocale.de);
    expect(deviceSendsErrorReports(), isFalse);
  });

  test('a setting changed here and another changed on another device are both '
      'kept', () async {
    await startDevice();
    await completeFirstRoundWith(
      accountSettingsRecord(language: 'english', sendErrorReports: true),
    );

    await sync().setLanguage(AppLanguage.german);
    await receiveFromServer(
      accountSettingsRecord(language: 'english', sendErrorReports: false),
      applyingSentCommands: false,
    );

    expect(deviceLanguage(), AppLanguage.german);
    expect(deviceSendsErrorReports(), isFalse);
    expect(await queuedCommands(harness), [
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
    expect(await queuedCommands(harness), isEmpty);
  });

  test('a change after the first sync goes into the account', () async {
    await startDevice();
    await completeFirstRoundWith(
      accountSettingsRecord(language: 'english', sendErrorReports: true),
    );

    await sync().setSendErrorReports(false);

    expect(deviceSendsErrorReports(), isFalse);
    expect(await queuedCommands(harness), [
      [
        'setFields',
        {'sendErrorReports': false},
      ],
    ]);
  });

  test('after sign-out the device keeps the values of the account', () async {
    await startDevice();
    await completeFirstRoundWith(
      accountSettingsRecord(language: 'english', sendErrorReports: true),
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
      accountSettingsRecord(language: 'english', sendErrorReports: true),
    );
    harness.server.answer(
      (_) => harness.response(
        token: 'next-token',
        scopes: [
          scopeBlock(
            personalScopeId,
            records: [
              accountSettingsRecord(language: 'system', sendErrorReports: true),
            ],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);

    await sync().setLanguage(AppLanguage.german);
    await pumpEventQueue();

    expect(deviceLanguage(), AppLanguage.german);
    expect(await queuedCommands(harness), [
      [
        'setFields',
        {'language': 'german'},
      ],
    ]);
  });

  group('without the right to write', () {
    final accountWithErrorReportsOn = accountSettingsRecord(
      language: 'english',
      sendErrorReports: true,
    );

    test('error reports switched off stay off after a round and a restart '
        'without a command or a notice', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountWithErrorReportsOn,
        status: readOnlyStatus,
      );

      await sync().setSendErrorReports(false);
      await syncWith(
        settings: accountWithErrorReportsOn,
        status: readOnlyStatus,
      );
      expect(deviceSendsErrorReports(), isFalse);
      await restartDevice();

      expect(deviceSendsErrorReports(), isFalse);
      expect(harness.crashReporter.calls, isNot(contains(startsWith('start'))));
      expect(await queuedCommands(harness), isEmpty);
      expect(await harness.core.watchNotices().first, isEmpty);
    });

    test('a changed language stays after a round', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountWithErrorReportsOn,
        status: readOnlyStatus,
      );

      await sync().setLanguage(AppLanguage.german);
      await syncWith(
        settings: accountWithErrorReportsOn,
        status: readOnlyStatus,
      );

      expect(deviceLanguage(), AppLanguage.german);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('changes that did not reach the preferences before the app ended '
        'apply after the restart', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountWithErrorReportsOn,
        status: readOnlyStatus,
      );
      await sync().setLanguage(AppLanguage.german);
      await sync().setSendErrorReports(false);

      await restartDevice(
        language: AppLanguage.english,
        sendsErrorReports: true,
      );

      expect(deviceLanguage(), AppLanguage.german);
      expect(deviceSendsErrorReports(), isFalse);
    });

    test('a setting changed here keeps its value while the other follows the '
        'account', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountWithErrorReportsOn,
        status: readOnlyStatus,
      );

      await sync().setSendErrorReports(false);
      await syncWith(
        settings: accountSettingsRecord(
          language: 'german',
          sendErrorReports: true,
        ),
      );

      expect(deviceLanguage(), AppLanguage.german);
      expect(deviceSendsErrorReports(), isFalse);
    });

    test('a device with error reports off keeps them off when it signs in to '
        'an account with them on', () async {
      await startDevice(sendsErrorReports: false);

      await completeFirstRoundWith(
        accountWithErrorReportsOn,
        status: readOnlyStatus,
      );

      expect(deviceSendsErrorReports(), isFalse);
      expect(harness.crashReporter.calls, isNot(contains(startsWith('start'))));
      expect(await queuedCommands(harness), isEmpty);
      await syncWith(
        settings: accountWithErrorReportsOn,
        status: readOnlyStatus,
      );
      expect(deviceSendsErrorReports(), isFalse);
    });

    test('a device that took off from the account at the sign-in does not '
        'switch off what another device switches on later', () async {
      await startDevice(sendsErrorReports: true);
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: false),
        status: readOnlyStatus,
      );
      expect(deviceSendsErrorReports(), isFalse);

      await syncWith(
        settings: accountWithErrorReportsOn,
        status: creditsStatus,
      );

      expect(deviceSendsErrorReports(), isTrue);
      expect(await queuedCommands(harness), isEmpty);
    });
  });

  group('a change rejected because the account may not write', () {
    test('keeps error reports off without starting the reporter and without '
        'a notice', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: creditsStatus,
      );
      await sync().setSendErrorReports(false);

      await rejectSentCommands(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: true,
        ),
        status: readOnlyStatus,
      );

      expect(deviceSendsErrorReports(), isFalse);
      expect(harness.crashReporter.calls.last, 'stop');
      expect(await queuedCommands(harness), isEmpty);
      expect(await harness.core.watchNotices().first, isEmpty);
    });

    test('keeps error reports off while the status is unknown and queues '
        'nothing again', () async {
      await startDevice(sendsErrorReports: false);
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
      );

      await rejectSentCommands(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: true,
        ),
      );

      expect(deviceSendsErrorReports(), isFalse);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('does not replace a later choice made without the right', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: false),
        status: creditsStatus,
      );
      await sync().setSendErrorReports(true);
      await syncWith(status: readOnlyStatus, commandStatus: 'failed');
      await sync().setSendErrorReports(false);

      await rejectSentCommands(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: false,
        ),
        status: readOnlyStatus,
      );

      expect(deviceSendsErrorReports(), isFalse);
    });

    for (final lastChoice in [false, true]) {
      test('keeps the later of two rejected choices, error reports '
          '${lastChoice ? 'on' : 'off'}', () async {
        final account = accountSettingsRecord(
          language: 'english',
          sendErrorReports: lastChoice,
        );
        await startDevice();
        await completeFirstRoundWith(account, status: creditsStatus);
        await sync().setSendErrorReports(!lastChoice);
        await sync().setSendErrorReports(lastChoice);
        expect(await queuedCommands(harness), hasLength(2));

        await rejectSentCommands(
          settings: accountSettingsRecord(
            language: 'english',
            sendErrorReports: !lastChoice,
          ),
          status: readOnlyStatus,
        );

        expect(deviceSendsErrorReports(), lastChoice);
      });
    }

    test('does not replace a choice made while the request was '
        'running', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: false),
        status: creditsStatus,
      );
      await sync().setSendErrorReports(true);
      final held = harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'next-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(
                commandId,
                'rejected',
                reason: 'accountMayNotWrite',
              ),
          ],
          scopes: [
            scopeBlock(
              personalScopeId,
              records: [
                accountSettingsRecord(
                  language: 'english',
                  sendErrorReports: true,
                ),
                accountStatusRecord(readOnlyStatus),
              ],
            ),
          ],
        ),
      );
      final round = harness.core.runRound();
      await held.arrived;
      await sync().setSendErrorReports(false);
      held.release();
      await round;
      await pumpEventQueue();
      expect(deviceSendsErrorReports(), isFalse);

      await rejectSentCommands(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: true,
        ),
        status: readOnlyStatus,
      );

      expect(deviceSendsErrorReports(), isFalse);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('goes into the account at once when the same response brings the '
        'right back', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: creditsStatus,
      );
      await sync().setSendErrorReports(false);

      await rejectSentCommands(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: true,
        ),
        status: creditsStatus,
      );

      expect(deviceSendsErrorReports(), isFalse);
      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'sendErrorReports': false},
        ],
      ]);
    });
  });

  test('a change rejected for another reason returns to the account and '
      'leaves a notice', () async {
    await startDevice();
    await completeFirstRoundWith(
      accountSettingsRecord(language: 'english', sendErrorReports: true),
    );
    await sync().setLanguage(AppLanguage.german);

    await syncWith(
      settings: accountSettingsRecord(
        language: 'english',
        sendErrorReports: true,
      ),
      commandStatus: 'rejected',
      reason: 'tooOld',
    );

    expect(deviceLanguage(), AppLanguage.english);
    expect(
      [
        for (final notice in await harness.core.watchNotices().first)
          notice.reason,
      ],
      ['tooOld'],
    );
  });

  group('once the account may write again', () {
    test('a language changed without the right goes into the account and the '
        'device follows the account from then on', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: readOnlyStatus,
      );
      await sync().setLanguage(AppLanguage.german);

      await syncWith(status: creditsStatus);

      expect(deviceLanguage(), AppLanguage.german);
      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'language': 'german'},
        ],
      ]);
      await syncWith(
        settings: accountSettingsRecord(
          language: 'english',
          sendErrorReports: true,
        ),
      );
      expect(deviceLanguage(), AppLanguage.english);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('the refresh after the transfer settles', () async {
      await startDevice();
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: readOnlyStatus,
      );
      await sync().setSendErrorReports(false);
      await syncWith(status: creditsStatus);
      var changes = 0;
      final subscription = harness.container
          .read(accountSettingsRepositoryProvider)
          .watchChanges()
          .listen((_) => changes++);
      addTearDown(subscription.cancel);

      await pumpEventQueue();

      expect(changes, 0);
    });

    for (final (description, accountValue, phoneSyncsFirst) in [
      ('the phone syncs first and the account has them on', true, true),
      ('the tablet syncs first and the account has them on', true, false),
      ('the phone syncs first and the account has no value', null, true),
      ('the tablet syncs first and the account has no value', null, false),
    ]) {
      test('error reports switched off on a phone and on on a tablet end up '
          'off on both when $description', () async {
        var account = accountValue;
        Map<String, Object?> accountRecord() => accountSettingsRecord(
          language: 'english',
          sendErrorReports: account,
        );

        Future<SyncTestHarness> startWithChoice({required bool choice}) async {
          await startDevice();
          await completeFirstRoundWith(accountRecord(), status: readOnlyStatus);
          await sync().setSendErrorReports(choice);
          return harness;
        }

        Future<void> syncDevice(SyncTestHarness device) async {
          harness = device;
          await syncWith(settings: accountRecord(), status: creditsStatus);
          for (final [_, fields] in await queuedCommands(harness)) {
            account =
                (fields! as Map<String, Object?>)['sendErrorReports']! as bool;
          }
          await syncWith(settings: accountRecord());
        }

        final phone = await startWithChoice(choice: false);
        final tablet = await startWithChoice(choice: true);
        final order = phoneSyncsFirst ? [phone, tablet] : [tablet, phone];
        for (final device in [...order, ...order]) {
          await syncDevice(device);
        }

        expect(account, isFalse);
        for (final device in order) {
          harness = device;
          expect(deviceSendsErrorReports(), isFalse);
        }
      });
    }
  });
}
