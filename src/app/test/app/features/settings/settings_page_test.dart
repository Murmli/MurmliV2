import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/settings/account_page.dart';
import 'package:app/app/features/settings/providers/external_url_launcher_provider.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/settings/widgets/language_choice_sheet.dart';
import 'package:app/app/ui_kit/components/lists/selectable_list_row.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fakes/crash_reporter.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/pump/pump_app.dart';

bool _switchValue(WidgetTester tester, String title) => tester
    .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title))
    .value;

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final translations = germanTranslations.settings;

  Future<ProviderContainer> openSettings(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      signedInAccount: const Account(id: 'account'),
    );
    await tester.tap(find.byTooltip(germanTranslations.home.settingsTooltip));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tapRow(WidgetTester tester, String label) async {
    final row = find.text(label);
    await tester.scrollUntilVisible(row, 100);
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  group('SettingsPage', () {
    testWidgets('settings button on home opens the settings page', (
      tester,
    ) async {
      await openSettings(tester);

      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('shows the appearance before the language', (tester) async {
      await openSettings(tester);

      expect(
        tester.getTopLeft(find.text(translations.theme.section)).dy,
        lessThan(
          tester.getTopLeft(find.text(translations.language.section).first).dy,
        ),
      );
    });

    testWidgets('shows the controls directly after the appearance', (
      tester,
    ) async {
      await openSettings(tester);

      final sectionTops = [
        for (final section in [
          translations.theme.section,
          translations.controls.section,
          translations.language.section,
        ])
          tester.getTopLeft(find.text(section).first).dy,
      ];
      expect(sectionTops, orderedEquals([...sectionTops]..sort()));
    });

    testWidgets(
      'the controls start with vibration on and the longer undo time off',
      (tester) async {
        await openSettings(tester);

        expect(_switchValue(tester, translations.controls.vibration), isTrue);
        expect(_switchValue(tester, translations.controls.longerUndo), isFalse);
      },
    );

    testWidgets(
      'toggling vibration and the longer undo time stores both on the device',
      (tester) async {
        addTearDown(() => AppHaptics.enabled = true);
        await openSettings(tester);

        await tapRow(tester, translations.controls.vibration);
        await tapRow(tester, translations.controls.longerUndo);

        final storedPreferences = await reopenPreferences();
        expect(
          (
            storedPreferences.getBool(PreferenceKeys.hapticsEnabled),
            storedPreferences.getBool(PreferenceKeys.longerDeletionUndo),
          ),
          (false, true),
        );
        expect(AppHaptics.enabled, isFalse);
        expect(_switchValue(tester, translations.controls.vibration), isFalse);
        expect(_switchValue(tester, translations.controls.longerUndo), isTrue);
      },
    );

    testWidgets('selecting dark switches the app to the dark theme', (
      tester,
    ) async {
      await openSettings(tester);

      await tapRow(tester, translations.theme.dark);

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
    });

    testWidgets('the language row shows the current language', (tester) async {
      await openSettings(tester);

      expect(
        find.descendant(
          of: find.widgetWithIcon(ListTile, Symbols.translate_rounded),
          matching: find.text(translations.language.system),
        ),
        findsOneWidget,
      );
      expect(find.text(translations.language.english), findsNothing);
    });

    testWidgets(
      'tapping the language row opens the choice with the current language selected',
      (tester) async {
        await openSettings(tester);

        await tester.ensureVisible(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();

        final rows = tester.widgetList<SelectableListRow>(
          find.descendant(
            of: find.byType(LanguageChoiceSheet),
            matching: find.byType(SelectableListRow),
          ),
        );
        expect(
          {for (final row in rows) row.title: row.isSelected},
          {
            translations.language.system: true,
            translations.language.german: false,
            translations.language.english: false,
          },
        );
      },
    );

    testWidgets(
      'choosing english in the language choice closes it and shows the texts in english',
      (tester) async {
        await openSettings(tester);
        await tester.ensureVisible(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();

        await tester.tap(find.text(translations.language.english));
        await tester.pumpAndSettle();

        expect(find.byType(LanguageChoiceSheet), findsNothing);
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Einstellungen'), findsNothing);
        expect(
          find.descendant(
            of: find.widgetWithIcon(ListTile, Symbols.translate_rounded),
            matching: find.text('English'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'switching crash reports off persists it and stops crash reporting',
      (tester) async {
        final container = await openSettings(tester);

        await tapRow(tester, translations.crashReporting.send);

        final storedPreferences = await reopenPreferences();
        expect(
          storedPreferences.getBool(PreferenceKeys.crashReportingEnabled),
          isFalse,
        );
        expect(
          (container.read(
            crashReporterProvider,
          ) as RecordingCrashReporter).calls,
          ['stop'],
        );
      },
    );

    testWidgets(
      'shows the account card first and neither sign out nor delete account',
      (tester) async {
        await openSettings(tester);

        expect(
          tester.getTopLeft(find.text(translations.account.cardTitle)).dy,
          lessThan(tester.getTopLeft(find.text(translations.theme.section)).dy),
        );
        expect(find.text(translations.account.cardSubtitle), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text(translations.about.licenses),
          100,
        );
        expect(find.text(translations.account.signOut), findsNothing);
        expect(find.text(translations.account.deleteAccount), findsNothing);
      },
    );

    testWidgets('tapping the account card opens the account page', (
      tester,
    ) async {
      await openSettings(tester);

      await tester.tap(find.text(translations.account.cardTitle));
      await tester.pumpAndSettle();

      expect(find.byType(AccountPage), findsOneWidget);
      expect(find.text(translations.account.signOut), findsOneWidget);
    });

    group('sending feedback', () {
      Future<void> tapFeedback(
        WidgetTester tester,
        ExternalUrlLauncher launcher,
      ) async {
        await pumpApp(
          tester,
          signedInAccount: const Account(id: 'account'),
          overrides: [externalUrlLauncherProvider.overrideWithValue(launcher)],
        );
        await tester.tap(
          find.byTooltip(germanTranslations.home.settingsTooltip),
        );
        await tester.pumpAndSettle();
        await tapRow(tester, translations.about.feedback);
      }

      testWidgets(
        'opens a mail to support with the app version in the subject and nothing about the account',
        (tester) async {
          final launched = <Uri>[];
          await tapFeedback(tester, (uri) async {
            launched.add(uri);
            return true;
          });

          expect(
            launched.single.toString(),
            'mailto:support@murmli.de?subject=Feedback%20zu%20Murmli%20'
            '(Version%20$pumpedAppVersion%20($pumpedBuildNumber))',
          );
          expect(find.byType(Dialog), findsNothing);
        },
      );

      for (final (scenario, launcher) in [
        ('no mail app opens', (Uri uri) async => false),
        (
          'the launcher throws',
          (Uri uri) async =>
              throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
        ),
      ]) {
        testWidgets('shows the support address when $scenario', (tester) async {
          await tapFeedback(tester, launcher);

          final dialog = translations.about.feedbackFailedDialog;
          expect(find.text(dialog.title), findsOneWidget);
          expect(
            find.text(dialog.message(address: 'support@murmli.de')),
            findsOneWidget,
          );
        });
      }
    });

    testWidgets('about section shows the app version', (tester) async {
      await openSettings(tester);

      const versionLabel = '$pumpedAppVersion ($pumpedBuildNumber)';
      await tester.scrollUntilVisible(find.text(versionLabel), 100);

      expect(find.text(versionLabel), findsOneWidget);
    });
  });
}
