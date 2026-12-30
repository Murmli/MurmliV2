import 'dart:math';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/settings/account_page.dart';
import 'package:app/app/features/settings/providers/external_url_launcher_provider.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/settings/widgets/about_section.dart';
import 'package:app/app/features/settings/widgets/credits_card.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle.dart';
import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../../helpers/account_profiles.dart';
import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/crash_reporter.dart';
import '../../../helpers/input/settings_rows.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/pump/pump_app.dart';
import '../credits/credits_test_setup.dart';

bool _switchValue(WidgetTester tester, String title) => tester
    .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title))
    .value;

ThemeMode? _appThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final translations = germanTranslations.settings;

  Future<ProviderContainer> openSettings(
    WidgetTester tester, {
    Map<String, Object> storedPreferences = const {},
    Answer respondFromApi = respondAsApi,
  }) async {
    final container = await pumpApp(
      tester,
      storedPreferences: storedPreferences,
      signedInAccount: const Account(id: 'account'),
      respondFromApi: respondFromApi,
    );
    await tester.tap(find.byTooltip(germanTranslations.home.settingsTooltip));
    await tester.pumpAndSettle();
    return container;
  }

  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  group('SettingsPage', () {
    testWidgets('settings button on home opens the settings page', (
      tester,
    ) async {
      await openSettings(tester);

      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('shows the controls directly after the appearance', (
      tester,
    ) async {
      await openSettings(tester);

      final sectionTops = [
        for (final section in [
          translations.theme.section,
          translations.controls.section,
          translations.crashReporting.section,
        ])
          tester.getTopLeft(find.text(section).first).dy,
      ];
      expect(sectionTops, orderedEquals([...sectionTops]..sort()));
    });

    testWidgets(
      'the topmost element of every card keeps 12 to its top edge, also when the text of an entry wraps',
      (tester) async {
        tester.view
          ..physicalSize = const Size(400, 2000)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await openSettings(tester);

        final cards = find.byType(CardGroup);
        final elements = find.byWidgetPredicate(
          (widget) =>
              widget is Text || widget is IconTile || widget is ThemeModeToggle,
        );
        expect(find.byType(AboutSection), findsOneWidget);
        expect(
          tester
              .getSize(find.text(translations.crashReporting.description))
              .height,
          greaterThan(tester.getSize(find.byType(IconTile).first).height),
        );
        expect([
          for (var index = 0; index < cards.evaluate().length; index++)
            tester
                    .renderObjectList<RenderBox>(
                      find.descendant(of: cards.at(index), matching: elements),
                    )
                    .map((element) => element.localToGlobal(Offset.zero).dy)
                    .reduce(min) -
                tester.getTopLeft(cards.at(index)).dy,
        ], everyElement(12));
      },
    );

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

        await tapSettingsRow(tester, translations.controls.vibration);
        await tapSettingsRow(tester, translations.controls.longerUndo);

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

      await tapSettingsRow(tester, translations.theme.dark);

      expect(_appThemeMode(tester), ThemeMode.dark);
    });

    testWidgets(
      'dragging the appearance toggle switches the app theme there and back '
      'before the finger is lifted, and the release keeps it',
      (tester) async {
        await openSettings(tester);
        final toggle = tester.getRect(find.byType(ThemeModeToggle));

        final gesture = await tester.startGesture(toggle.center);
        await gesture.moveBy(const Offset(kTouchSlop + 1, 0));
        await gesture.moveBy(Offset(toggle.width / 2, 0));
        await tester.pumpAndSettle();
        expect(_appThemeMode(tester), ThemeMode.dark);

        await gesture.moveBy(Offset(-toggle.width, 0));
        await tester.pumpAndSettle();
        expect(_appThemeMode(tester), ThemeMode.light);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(_appThemeMode(tester), ThemeMode.light);
      },
    );

    testWidgets(
      'switching crash reports off persists it and stops crash reporting',
      (tester) async {
        final container = await openSettings(
          tester,
          storedPreferences: {PreferenceKeys.crashReportingEnabled: true},
        );

        await tapSettingsRow(tester, translations.crashReporting.send);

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
        expect(find.text(confirmedProfile.displayName), findsOneWidget);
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

    group('the card of the credits', () {
      late Answer answerCredits;
      late int creditRequestCount;

      setUp(() {
        creditRequestCount = 0;
        answerCredits = (_) async => jsonResponse(creditsBody(balance: 12));
      });

      Future<ProviderContainer> openSettingsWithCredits(WidgetTester tester) =>
          openSettings(
            tester,
            respondFromApi: (request) {
              if (request.uri.path != '/v1/credits') {
                return respondAsApi(request);
              }
              creditRequestCount++;
              return answerCredits(request);
            },
          );

      testWidgets('shows the balance and opens the credits page, from which '
          'the way back leads to the settings', (tester) async {
        await openSettingsWithCredits(tester);

        await tester.tap(find.text('12'));
        await tester.pumpAndSettle();
        expect(find.byType(CreditsPage), findsOneWidget);

        await tester.tap(find.byTooltip('Zurück'));
        await tester.pumpAndSettle();
        expect(find.byType(CreditsPage), findsNothing);
        expect(find.byType(SettingsPage), findsOneWidget);
      });

      testWidgets('shows no number without credits and still opens the page', (
        tester,
      ) async {
        answerCredits = withoutNetwork;
        await openSettingsWithCredits(tester);
        expect(
          find.descendant(
            of: find.byType(CreditsCard),
            matching: find.byType(Text),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text(germanTranslations.credits.title));
        await tester.pumpAndSettle();
        expect(find.byType(CreditsPage), findsOneWidget);
      });

      testWidgets('every opening of the settings fetches the credits, and when '
          'they may be outdated, the balance fades and screen readers hear '
          'it', (tester) async {
        final handle = tester.ensureSemantics();
        Color? balanceColor() =>
            tester.widget<Text>(find.text('12')).style?.color;
        final settingsButton = find.byTooltip(
          germanTranslations.home.settingsTooltip,
        );
        await openSettingsWithCredits(tester);
        expect(creditRequestCount, 1);
        expect(find.semantics.byValue('12 Credits'), findsOneWidget);
        final currentColor = balanceColor();

        answerCredits = unavailable;
        await tester.tap(find.byTooltip('Zurück'));
        await tester.pumpAndSettle();
        await tester.tap(settingsButton);
        await tester.pumpAndSettle();

        expect(creditRequestCount, 2);
        expect(balanceColor(), isNot(currentColor));
        expect(
          find.semantics.byValue('12 Credits, Der Stand kann veraltet sein'),
          findsOneWidget,
        );
        handle.dispose();
      });

      testWidgets('scrolling it out of view and back fetches nothing', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(320, 300)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await openSettingsWithCredits(tester);
        final page = find.descendant(
          of: find.byType(SettingsPage),
          matching: find.byType(ListView),
        );

        await tester.drag(page, const Offset(0, -2000));
        await tester.pumpAndSettle();
        await tester.drag(page, const Offset(0, 2000));
        await tester.pumpAndSettle();

        expect(find.text('12'), findsOneWidget);
        expect(creditRequestCount, 1);
      });
    });

    group('sending feedback', () {
      Future<ProviderContainer> tapFeedback(
        WidgetTester tester,
        ExternalUrlLauncher launcher, {
        bool networkAvailable = true,
        List<Override> overrides = const [],
      }) async {
        final container = await pumpApp(
          tester,
          signedInAccount: const Account(id: 'account'),
          networkAvailable: networkAvailable,
          overrides: [
            externalUrlLauncherProvider.overrideWithValue(launcher),
            ...overrides,
          ],
        );
        await tester.tap(
          find.byTooltip(germanTranslations.home.settingsTooltip),
        );
        await tester.pumpAndSettle();
        await tapSettingsRow(tester, translations.about.feedback);
        return container;
      }

      testWidgets(
        'opens a mail to support with the app version in the subject and the account ID only in the text',
        (tester) async {
          final launched = <Uri>[];
          await tapFeedback(tester, (uri) async {
            launched.add(uri);
            return true;
          });

          expect(
            launched.single.toString(),
            'mailto:support@murmli.de?subject=Feedback%20zu%20Murmli%20'
            '(Version%20$pumpedAppVersion%20($pumpedBuildNumber))'
            '&body=%0D%0A%0D%0AKonto-ID%3A%20account',
          );
          expect(find.byType(Dialog), findsNothing);
        },
      );

      testWidgets('without an account the mail opens without a text', (
        tester,
      ) async {
        final launched = <Uri>[];
        final container = await pumpApp(
          tester,
          overrides: [
            externalUrlLauncherProvider.overrideWithValue((uri) async {
              launched.add(uri);
              return true;
            }),
          ],
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TranslationProvider(
              child: MaterialApp(
                theme: AppTheme.light,
                home: const Scaffold(body: AboutSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(translations.about.feedback));
        await tester.pumpAndSettle();

        expect(
          launched.single.toString(),
          'mailto:support@murmli.de?subject=Feedback%20zu%20Murmli%20'
          '(Version%20$pumpedAppVersion%20($pumpedBuildNumber))',
        );
      });

      testWidgets('after a switch of the account the mail names only the new '
          'ID', (tester) async {
        final launched = <Uri>[];
        final container = await tapFeedback(
          tester,
          (uri) async {
            launched.add(uri);
            return true;
          },
          networkAvailable: false,
          overrides: [
            appForegroundProvider.overrideWithBuild((ref, notifier) => false),
          ],
        );

        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'new-id',
        );
        await tester.pumpAndSettle();
        await tapSettingsRow(tester, translations.about.feedback);

        expect(
          [for (final uri in launched) uri.queryParameters['body']],
          ['\r\n\r\nKonto-ID: account', '\r\n\r\nKonto-ID: new-id'],
        );
      });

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
