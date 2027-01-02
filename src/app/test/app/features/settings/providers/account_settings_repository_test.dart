import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/providers/account_settings_repository.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../../helpers/authentication.dart';
import '../../../core/sync/sync_test_setup.dart';
import 'account_settings_test_setup.dart';

void main() {
  late SyncTestHarness harness;
  late AccountSettingsRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountSettingsDataType(), AccountStatusDataType()],
    );
    repository = harness.container.read(accountSettingsRepositoryProvider);
  });

  Future<void> completeFirstRoundWith(
    Map<String, Object?>? record, {
    AccountStatus? status,
  }) => harness.completeFirstRound(
    records: [?record, if (status != null) accountStatusRecord(status)],
  );

  Future<void> receiveStatus(AccountStatus status) async {
    harness.server.answer(
      (_) => harness.response(
        token: 'next-token',
        scopes: [
          scopeBlock(personalScopeId, records: [accountStatusRecord(status)]),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
  }

  Future<List<(String?, bool?)>> storedOverrides() async => [
    for (final overrides
        in await harness.database
            .select(harness.database.accountSettingsOverrides)
            .get())
      (overrides.language, overrides.sendErrorReports),
  ];

  group('reconcileAndRead', () {
    for (final (
          description,
          accountRecord,
          deviceLanguage,
          deviceSendsErrorReports,
          expectedCommands,
          expectedSettings,
        )
        in <
          (
            String,
            Map<String, Object?>?,
            AppLanguage,
            bool?,
            List<List<Object?>>,
            EffectiveAccountSettings,
          )
        >[
          (
            'without account settings and a device on system with error '
                'reports on creates only error reports on',
            null,
            AppLanguage.system,
            true,
            [
              [
                'create',
                {'sendErrorReports': true},
              ],
            ],
            (language: null, sendErrorReports: true),
          ),
          (
            'without account settings and a device on german with error '
                'reports off creates both',
            null,
            AppLanguage.german,
            false,
            [
              [
                'create',
                {'language': 'german', 'sendErrorReports': false},
              ],
            ],
            (language: 'german', sendErrorReports: false),
          ),
          (
            'with an account on english with error reports on and a device on '
                'german with error reports off sets only error reports off',
            accountSettingsRecord(language: 'english', sendErrorReports: true),
            AppLanguage.german,
            false,
            [
              [
                'setFields',
                {'sendErrorReports': false},
              ],
            ],
            (language: 'english', sendErrorReports: false),
          ),
          (
            'with an account on english with error reports off and a device '
                'on system with error reports on queues nothing',
            accountSettingsRecord(language: 'english', sendErrorReports: false),
            AppLanguage.system,
            true,
            [],
            (language: 'english', sendErrorReports: false),
          ),
          (
            'with an account without values and a device on english with '
                'error reports on sets both',
            accountSettingsRecord(),
            AppLanguage.english,
            true,
            [
              [
                'setFields',
                {'language': 'english', 'sendErrorReports': true},
              ],
            ],
            (language: 'english', sendErrorReports: true),
          ),
          (
            'with an account with error reports on and a device on german '
                'without a choice sets only the language',
            accountSettingsRecord(sendErrorReports: true),
            AppLanguage.german,
            null,
            [
              [
                'setFields',
                {'language': 'german'},
              ],
            ],
            (language: 'german', sendErrorReports: true),
          ),
          (
            'without account settings and a device on german without a choice '
                'creates only the language',
            null,
            AppLanguage.german,
            null,
            [
              [
                'create',
                {'language': 'german'},
              ],
            ],
            (language: 'german', sendErrorReports: null),
          ),
        ]) {
      test(description, () async {
        await completeFirstRoundWith(accountRecord);

        final settings = await repository.reconcileAndRead(
          deviceLanguage: deviceLanguage,
          deviceSendsErrorReports: deviceSendsErrorReports,
        );

        expect(settings, expectedSettings);
        expect(await queuedCommands(harness), expectedCommands);
      });
    }

    test('a second call after the merge queues nothing', () async {
      await completeFirstRoundWith(null);
      await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.german,
        deviceSendsErrorReports: true,
      );
      final commandsAfterMerge = await queuedCommands(harness);

      final settings = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.english,
        deviceSendsErrorReports: false,
      );

      expect(settings, (language: 'german', sendErrorReports: true));
      expect(await queuedCommands(harness), commandsAfterMerge);
    });

    test('after sign-out and a new first sync merges again', () async {
      await completeFirstRoundWith(null);
      await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.german,
        deviceSendsErrorReports: true,
      );
      await harness.core.adoptAccount(null);
      await harness.core.adoptAccount(accountId);
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'german', sendErrorReports: true),
      );

      final settings = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.german,
        deviceSendsErrorReports: false,
      );

      expect(settings, (language: 'german', sendErrorReports: false));
      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'sendErrorReports': false},
        ],
      ]);
    });

    test('before the first completed sync throws SyncNotReadyException', () {
      expect(
        repository.reconcileAndRead(
          deviceLanguage: AppLanguage.german,
          deviceSendsErrorReports: false,
        ),
        throwsA(isA<SyncNotReadyException>()),
      );
    });
  });

  group('setLanguage', () {
    test(
      'without account settings creates them with only the language',
      () async {
        await completeFirstRoundWith(null);

        await repository.setLanguage(AppLanguage.system);

        expect(await queuedCommands(harness), [
          [
            'create',
            {'language': 'system'},
          ],
        ]);
      },
    );

    test('with another language sets only the language', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
      );

      await repository.setLanguage(AppLanguage.german);

      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'language': 'german'},
        ],
      ]);
    });

    test('with the same language queues nothing', () async {
      await completeFirstRoundWith(accountSettingsRecord(language: 'german'));

      await repository.setLanguage(AppLanguage.german);

      expect(await queuedCommands(harness), isEmpty);
    });

    test('before the first completed sync throws SyncNotReadyException', () {
      expect(
        repository.setLanguage(AppLanguage.german),
        throwsA(isA<SyncNotReadyException>()),
      );
    });
  });

  group('setSendErrorReports', () {
    test('without account settings creates them with only error '
        'reports', () async {
      await completeFirstRoundWith(null);

      await repository.setSendErrorReports(false);

      expect(await queuedCommands(harness), [
        [
          'create',
          {'sendErrorReports': false},
        ],
      ]);
    });

    test('with another value sets only error reports', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
      );

      await repository.setSendErrorReports(false);

      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'sendErrorReports': false},
        ],
      ]);
    });

    test('with the same value queues nothing', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(sendErrorReports: false),
      );

      await repository.setSendErrorReports(false);

      expect(await queuedCommands(harness), isEmpty);
    });
  });

  group('without the right to write', () {
    test('a change is stored for the device and queues nothing', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: readOnlyStatus,
      );

      await repository.setLanguage(AppLanguage.german);
      await repository.setSendErrorReports(false);

      expect(await storedOverrides(), [('german', false)]);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('the merge stores what it would send and runs only once', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(sendErrorReports: true),
        status: readOnlyStatus,
      );

      final merged = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.german,
        deviceSendsErrorReports: false,
      );
      await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.english,
        deviceSendsErrorReports: true,
      );

      expect(merged, (language: 'german', sendErrorReports: false));
      expect(await storedOverrides(), [('german', false)]);
      expect(await queuedCommands(harness), isEmpty);
    });

    test('the merge keeps a choice the preferences of the device missed '
        'because the app ended', () async {
      await completeFirstRoundWith(null, status: readOnlyStatus);
      await repository.setSendErrorReports(false);

      final settings = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.system,
        deviceSendsErrorReports: true,
      );

      expect(settings.sendErrorReports, isFalse);
    });
  });

  group('once the account may write again', () {
    for (final (
          description,
          accountSendsErrorReports,
          deviceChoice,
          expectedCommands,
          expectedValue,
        )
        in <(String, bool?, bool, List<List<Object?>>, bool)>[
          (
            'off replaces on in the account',
            true,
            false,
            [
              [
                'setFields',
                {'sendErrorReports': false},
              ],
            ],
            false,
          ),
          ('on does not replace off in the account', false, true, [], false),
          (
            'on goes into an account without a value',
            null,
            true,
            [
              [
                'setFields',
                {'sendErrorReports': true},
              ],
            ],
            true,
          ),
        ]) {
      test('error reports chosen without the right: $description', () async {
        await completeFirstRoundWith(
          accountSettingsRecord(
            language: 'english',
            sendErrorReports: accountSendsErrorReports,
          ),
          status: readOnlyStatus,
        );
        await repository.setSendErrorReports(deviceChoice);
        await receiveStatus(creditsStatus);

        final settings = await repository.reconcileAndRead(
          deviceLanguage: AppLanguage.english,
          deviceSendsErrorReports: deviceChoice,
        );

        expect(settings, (
          language: 'english',
          sendErrorReports: expectedValue,
        ));
        expect(await queuedCommands(harness), expectedCommands);
        expect(await storedOverrides(), isEmpty);
      });
    }

    test('a new choice equal to the account wins over the stored one and '
        'keeps the other setting', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english', sendErrorReports: true),
        status: readOnlyStatus,
      );
      await repository.setSendErrorReports(false);
      await repository.setLanguage(AppLanguage.german);
      await receiveStatus(creditsStatus);

      await repository.setSendErrorReports(true);
      expect(await queuedCommands(harness), isEmpty);
      final settings = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.german,
        deviceSendsErrorReports: true,
      );

      expect(settings, (language: 'german', sendErrorReports: true));
      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'language': 'german'},
        ],
      ]);
    });

    test('a new language wins over the stored one', () async {
      await completeFirstRoundWith(
        accountSettingsRecord(language: 'english'),
        status: readOnlyStatus,
      );
      await repository.setLanguage(AppLanguage.german);
      await receiveStatus(creditsStatus);

      await repository.setLanguage(AppLanguage.system);
      final settings = await repository.reconcileAndRead(
        deviceLanguage: AppLanguage.system,
        deviceSendsErrorReports: null,
      );

      expect(settings.language, 'system');
      expect(await queuedCommands(harness), [
        [
          'setFields',
          {'language': 'system'},
        ],
      ]);
    });
  });
}
