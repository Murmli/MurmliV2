import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporting_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../helpers/fakes/crash_reporter.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

void main() {
  RecordingCrashReporter crashReporterOf(ProviderContainer container) =>
      container.read(crashReporterProvider) as RecordingCrashReporter;

  group('CrashReporting', () {
    test('start without a stored choice starts no crash reporting', () async {
      final container = createContainer(
        await createPreferences(),
        flavor: Flavor.development,
        debugBuild: false,
      );

      await container.read(crashReportingProvider.notifier).start();

      expect(crashReporterOf(container).calls, isEmpty);
    });

    for (final flavor in [Flavor.development, Flavor.production]) {
      test(
        'start with error reports switched on in ${flavor.name} starts crash reporting with the flavor as environment',
        () async {
          final container = createContainer(
            await createPreferences({
              PreferenceKeys.crashReportingEnabled: true,
            }),
            flavor: flavor,
            debugBuild: false,
          );

          await container.read(crashReportingProvider.notifier).start();

          expect(crashReporterOf(container).calls, [
            'start ${flavor.name}',
            'user none',
          ]);
        },
      );
    }

    test('start in local starts no crash reporting', () async {
      final container = createContainer(
        await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
        flavor: Flavor.local,
        debugBuild: false,
      );

      await container.read(crashReportingProvider.notifier).start();

      expect(crashReporterOf(container).calls, isEmpty);
    });

    test('start in a debug build starts no crash reporting', () async {
      final container = createContainer(
        await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
        flavor: Flavor.development,
        debugBuild: true,
      );

      await container.read(crashReportingProvider.notifier).start();

      expect(crashReporterOf(container).calls, isEmpty);
    });

    test('setEnabled false persists the choice and stops crash reporting, so the next app start reports nothing', () async {
      final container = createContainer(
        await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
      );

      await container.read(crashReportingProvider.notifier).setEnabled(false);

      expect(container.read(crashReportingProvider), isFalse);
      expect(crashReporterOf(container).calls, ['stop']);
      final restartedContainer = createContainer(
        await reopenPreferences(),
        flavor: Flavor.development,
        debugBuild: false,
      );
      await restartedContainer.read(crashReportingProvider.notifier).start();
      expect(crashReporterOf(restartedContainer).calls, isEmpty);
    });

    test(
      'setEnabled true after switching off starts crash reporting again',
      () async {
        final container = createContainer(
          await createPreferences({
            PreferenceKeys.crashReportingEnabled: false,
          }),
          flavor: Flavor.development,
          debugBuild: false,
        );

        await container.read(crashReportingProvider.notifier).setEnabled(true);

        expect(container.read(crashReportingProvider), isTrue);
        expect(crashReporterOf(container).calls, [
          'start development',
          'user none',
        ]);
      },
    );

    test('setEnabled true while stopping starts crash reporting only after the stop finished', () async {
      final container = createContainer(
        await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
        flavor: Flavor.development,
        debugBuild: false,
      );
      final crashReporter = crashReporterOf(container)
        ..pendingStop = Completer();
      final notifier = container.read(crashReportingProvider.notifier);

      final switchedOff = notifier.setEnabled(false);
      final switchedOn = notifier.setEnabled(true);
      await pumpEventQueue();

      expect(crashReporter.calls, ['stop']);
      crashReporter.pendingStop!.complete();
      await Future.wait([switchedOff, switchedOn]);
      expect(crashReporter.calls, ['stop', 'start development', 'user none']);
    });

    test(
      'signing in while crash reporting runs reports the account id as user',
      () async {
        final container = createContainer(
          await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
          flavor: Flavor.development,
          debugBuild: false,
        );
        await container.read(crashReportingProvider.notifier).start();

        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'account',
        );

        expect(crashReporterOf(container).calls, [
          'start development',
          'user none',
          'user account',
        ]);
      },
    );

    test('setEnabled true after switching off reports the signed-in account as user after the new start', () async {
      final container = createContainer(
        await createPreferences({PreferenceKeys.crashReportingEnabled: true}),
        flavor: Flavor.development,
        debugBuild: false,
        signedInAccount: const Account(id: 'account'),
      );
      final notifier = container.read(crashReportingProvider.notifier);

      await notifier.setEnabled(false);
      await notifier.setEnabled(true);

      expect(crashReporterOf(container).calls, [
        'stop',
        'start development',
        'user account',
      ]);
    });

    test(
      'signing in while crash reporting is switched off reports no user',
      () async {
        final container = createContainer(
          await createPreferences({
            PreferenceKeys.crashReportingEnabled: false,
          }),
          flavor: Flavor.development,
          debugBuild: false,
        );
        await container.read(crashReportingProvider.notifier).start();

        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'account',
        );

        expect(crashReporterOf(container).calls, isEmpty);
      },
    );
  });
}
