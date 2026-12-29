import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/providers/account_settings_repository.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../../../core/sync/sync_test_setup.dart';
import 'account_settings_test_setup.dart';

void main() {
  late SyncTestHarness harness;
  late AccountSettingsRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountSettingsDataType()],
    );
    repository = harness.container.read(accountSettingsRepositoryProvider);
  });

  Future<void> completeFirstRoundWith(Map<String, Object?>? record) =>
      harness.completeFirstRound(records: [?record]);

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
            SyncedAccountSettings,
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
}
