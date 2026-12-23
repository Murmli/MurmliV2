import 'dart:async';

import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/onboarding/widgets/sign_in_options.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/crash_reporter.dart';
import '../../../helpers/fakes/google_sign_in.dart';
import '../../../helpers/fakes/sign_in_with_apple.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/pump/pump_app.dart';

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final translations = germanTranslations.onboarding;

  final mobilePlatforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  Finder getStartedButton() =>
      find.widgetWithText(FilledButton, translations.getStarted);

  Finder legalNote() => find.text(translations.legalNote);

  List<String> featureTitles() => [
    translations.features.assistant.title,
    translations.features.calories.title,
    translations.features.shopping.title,
    translations.features.planning.title,
  ];

  Future<ProviderContainer> pumpSignInStep(
    WidgetTester tester, {
    required Flavor flavor,
    bool? debugBuild,
    Map<String, Object> storedPreferences = const {},
  }) async {
    final container = await pumpApp(
      tester,
      flavor: flavor,
      debugBuild: debugBuild,
      storedPreferences: storedPreferences,
    );
    await tester.tap(getStartedButton());
    await tester.pumpAndSettle();
    return container;
  }

  Finder emailField() =>
      find.widgetWithText(TextField, translations.emailSignIn.email);

  Finder passwordField() =>
      find.widgetWithText(TextField, translations.emailSignIn.password);

  Finder submitButton() =>
      find.widgetWithText(FilledButton, translations.emailSignIn.submit);

  Finder googleButton() =>
      find.bySemanticsLabel(translations.continueWithGoogle);

  Finder crashReportingSwitch() => find.widgetWithText(
    SwitchListTile,
    germanTranslations.settings.crashReporting.send,
  );

  bool crashReportingSwitchValue(WidgetTester tester) =>
      tester.widget<SwitchListTile>(crashReportingSwitch()).value;

  Future<void> tapCrashReportingSwitch(WidgetTester tester) async {
    await tester.ensureVisible(crashReportingSwitch());
    await tester.pump();
    await tester.tap(crashReportingSwitch());
    await tester.pumpAndSettle();
  }

  Future<void> enterCredentials(WidgetTester tester) async {
    await tester.enterText(emailField(), '  $signInEmail ');
    await tester.enterText(passwordField(), signInPassword);
  }

  Future<void> tapAppleButton(WidgetTester tester) async {
    final appleButton = find.byType(SignInWithAppleButton);
    await tester.ensureVisible(appleButton);
    await tester.pump();
    await tester.tap(appleButton);
    await tester.pumpAndSettle();
  }

  Future<void> tapGoogleButton(WidgetTester tester) async {
    await tester.ensureVisible(googleButton());
    await tester.pump();
    await tester.tap(googleButton());
    await tester.pumpAndSettle();
  }

  group('OnboardingPage', () {
    testWidgets(
      'the welcome step shows the features and the get started button without the sign-in',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await pumpApp(tester, flavor: Flavor.development);

        for (final title in featureTitles()) {
          expect(find.text(title), findsOneWidget);
        }
        expect(getStartedButton(), findsOneWidget);
        expect(find.byType(SignInOptions), findsNothing);
        expect(crashReportingSwitch(), findsNothing);
        expect(legalNote(), findsNothing);
      },
    );

    testWidgets(
      'tapping get started shows the features, the sign-in options, the error reports switch without description and the legal note',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await pumpSignInStep(tester, flavor: Flavor.development);

        for (final title in featureTitles()) {
          expect(find.text(title), findsOneWidget);
        }
        expect(getStartedButton(), findsNothing);
        expect(googleButton(), findsOneWidget);
        expect(crashReportingSwitch(), findsOneWidget);
        expect(
          find.text(germanTranslations.settings.crashReporting.description),
          findsNothing,
        );
        expect(legalNote(), findsOneWidget);
      },
    );

    testWidgets('tapping get started announces the sign-in heading', (
      tester,
    ) async {
      await pumpApp(tester, flavor: Flavor.local);
      tester.takeAnnouncements();

      await tester.tap(getStartedButton());
      await tester.pumpAndSettle();

      expect(tester.takeAnnouncements(), [
        isAccessibilityAnnouncement(translations.signInTitle),
      ]);
    });

    testWidgets(
      'tapping back on the sign-in step shows the welcome step again and announces its headline',
      (tester) async {
        await pumpSignInStep(tester, flavor: Flavor.local);
        tester.takeAnnouncements();

        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(
              tester.element(find.byType(OnboardingPage)),
            ).backButtonTooltip,
          ),
        );
        await tester.pumpAndSettle();

        expect(getStartedButton(), findsOneWidget);
        expect(emailField(), findsNothing);
        expect(tester.takeAnnouncements(), [
          isAccessibilityAnnouncement(translations.headline),
        ]);
      },
    );

    testWidgets(
      'the system back on the sign-in step shows the welcome step again',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await pumpSignInStep(tester, flavor: Flavor.development);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(getStartedButton(), findsOneWidget);
        expect(googleButton(), findsNothing);
      },
    );

    testWidgets(
      'with the flavor development tapping the Apple button with a successful sign-in opens home',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        installFakeSignInWithApple();
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.development,
        );
        recordAuthenticationRequests(container);

        await tapAppleButton(tester);

        expect(find.byType(HomePage), findsOneWidget);
        expect(find.byType(OnboardingPage), findsNothing);
      },
    );

    testWidgets(
      'with the flavor development tapping the Apple button with a failed sign-in shows the failure and the Apple button again',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        installFakeSignInWithApple();
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.development,
        );
        recordAuthenticationRequests(
          container,
          respondFromAuth: (_) async => ResponseBody.fromString('', 401),
        );

        await tapAppleButton(tester);

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(
          find.widgetWithText(SnackBar, translations.signInFailed),
          findsOneWidget,
        );
        expect(find.byType(SignInWithAppleButton), findsOneWidget);
      },
    );

    testWidgets(
      'with the flavor development canceling the Apple dialog shows the Apple button again without a snackbar',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        installFakeSignInWithApple(
          exception: const SignInWithAppleAuthorizationException(
            code: AuthorizationErrorCode.canceled,
            message: 'The user canceled the authorization attempt.',
          ),
        );
        await pumpSignInStep(tester, flavor: Flavor.development);

        await tapAppleButton(tester);

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byType(SignInWithAppleButton), findsOneWidget);
      },
    );

    testWidgets(
      'with the flavor development on Android tapping the Google button with a successful sign-in opens home',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        installFakeGoogleSignIn();
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.development,
        );
        recordAuthenticationRequests(container);

        await tapGoogleButton(tester);

        expect(find.byType(HomePage), findsOneWidget);
        expect(find.byType(OnboardingPage), findsNothing);
      },
    );

    testWidgets(
      'with the flavor development on Android canceling the Google dialog shows the Google button again without a snackbar',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        installFakeGoogleSignIn(
          exception: const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
          ),
        );
        await pumpSignInStep(tester, flavor: Flavor.development);

        await tapGoogleButton(tester);

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(
          tester.getSemantics(googleButton()),
          isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
        );
      },
    );

    testWidgets(
      'with the flavor development on Android tapping the Google button again while the sign-in is running starts no second sign-in',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        final googleSignIn = installFakeGoogleSignIn();
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.development,
        );
        final socialSignInResponseReleased = Completer<void>();
        recordAuthenticationRequests(
          container,
          respondFromAuth: (request) async {
            if (request.uri.path == socialSignInPath) {
              await socialSignInResponseReleased.future;
            }
            return respondAsAuth(request);
          },
        );
        await tester.ensureVisible(googleButton());
        await tester.pump();

        await tester.tap(googleButton());
        await tester.pump();
        await tester.tap(googleButton());
        await tester.pump();

        expect(
          tester.getSemantics(googleButton()),
          isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
        );
        socialSignInResponseReleased.complete();
        await tester.pumpAndSettle();
        expect(googleSignIn.authenticateCalls, 1);
        expect(find.byType(HomePage), findsOneWidget);
      },
    );

    testWidgets(
      'with the flavor development on a small screen the sign-in step shows the sign-in options fully without scrolling',
      variant: mobilePlatforms,
      (tester) async {
        const screenSize = Size(375, 667);
        tester.view
          ..physicalSize = screenSize
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpSignInStep(tester, flavor: Flavor.development);

        final signInOptions = tester.getRect(find.byType(SignInOptions));

        expect(signInOptions.isEmpty, isFalse);
        expect(
          (Offset.zero & screenSize).intersect(signInOptions),
          signInOptions,
        );
      },
    );

    testWidgets(
      'with the flavor development on Android the Google button has a tap area at least 48 high',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await pumpSignInStep(tester, flavor: Flavor.development);

        expect(
          tester.getSize(googleButton()).height,
          greaterThanOrEqualTo(kMinInteractiveDimension),
        );
      },
    );

    for (final flavor in [Flavor.development, Flavor.production]) {
      testWidgets(
        'with the flavor ${flavor.name} on Android shows the Google button and no Apple button',
        variant: TargetPlatformVariant.only(TargetPlatform.android),
        (tester) async {
          await pumpSignInStep(tester, flavor: flavor);

          expect(find.byType(OnboardingPage), findsOneWidget);
          expect(googleButton(), findsOneWidget);
          expect(find.byType(SignInWithAppleButton), findsNothing);
        },
      );

      testWidgets(
        'with the flavor ${flavor.name} on iOS shows the Apple button and no Google button',
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
        (tester) async {
          await pumpSignInStep(tester, flavor: flavor);

          expect(find.byType(SignInWithAppleButton), findsOneWidget);
          expect(googleButton(), findsNothing);
        },
      );

      testWidgets(
        'with the flavor ${flavor.name} shows no email form',
        variant: mobilePlatforms,
        (tester) async {
          await pumpSignInStep(tester, flavor: flavor);

          expect(find.byType(OnboardingPage), findsOneWidget);
          expect(emailField(), findsNothing);
          expect(passwordField(), findsNothing);
          expect(submitButton(), findsNothing);
        },
      );
    }

    testWidgets(
      'with the flavor local shows the email form and neither the Apple nor the Google button',
      variant: mobilePlatforms,
      (tester) async {
        await pumpSignInStep(tester, flavor: Flavor.local);

        expect(emailField(), findsOneWidget);
        expect(passwordField(), findsOneWidget);
        expect(submitButton(), findsOneWidget);
        expect(find.byType(SignInWithAppleButton), findsNothing);
        expect(googleButton(), findsNothing);
      },
    );

    testWidgets(
      'with the flavor local tapping sign-in sends the trimmed email with the password and opens home',
      (tester) async {
        final container = await pumpSignInStep(tester, flavor: Flavor.local);
        final requests = recordAuthenticationRequests(container);
        await enterCredentials(tester);

        await tester.ensureVisible(submitButton());
        await tester.pump();
        await tester.tap(submitButton());
        await tester.pumpAndSettle();

        expect(requests.auth.requests.first.data, {
          'email': signInEmail,
          'password': signInPassword,
        });
        expect(find.byType(HomePage), findsOneWidget);
        expect(find.byType(OnboardingPage), findsNothing);
      },
    );

    testWidgets(
      'with the flavor local submitting rejected credentials from the password field shows the invalid credentials message and the form again',
      (tester) async {
        final container = await pumpSignInStep(tester, flavor: Flavor.local);
        recordAuthenticationRequests(
          container,
          respondFromAuth: (_) async => ResponseBody.fromString('', 401),
        );
        await enterCredentials(tester);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(
          find.widgetWithText(
            SnackBar,
            translations.emailSignIn.invalidCredentials,
          ),
          findsOneWidget,
        );
        expect(emailField(), findsOneWidget);
        expect(submitButton(), findsOneWidget);
      },
    );

    testWidgets(
      'with the flavor local submitting again while the email sign-in is running disables the fields and sends no second request',
      (tester) async {
        final container = await pumpSignInStep(tester, flavor: Flavor.local);
        final emailSignInResponseReleased = Completer<void>();
        final requests = recordAuthenticationRequests(
          container,
          respondFromAuth: (request) async {
            if (request.uri.path == emailSignInPath) {
              await emailSignInResponseReleased.future;
            }
            return respondAsAuth(request);
          },
        );
        await enterCredentials(tester);
        await tester.ensureVisible(submitButton());
        await tester.pump();

        await tester.tap(submitButton());
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.tap(find.byType(FilledButton));
        await tester.pump();

        expect(tester.widget<TextField>(emailField()).enabled, isFalse);
        expect(tester.widget<TextField>(passwordField()).enabled, isFalse);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        emailSignInResponseReleased.complete();
        await tester.pumpAndSettle();
        expect(
          requests.auth.requests.where(
            (request) => request.uri.path == emailSignInPath,
          ),
          hasLength(1),
        );
        expect(find.byType(HomePage), findsOneWidget);
      },
    );

    testWidgets('without a stored choice the error reports switch is off', (
      tester,
    ) async {
      await pumpSignInStep(tester, flavor: Flavor.local);

      expect(crashReportingSwitchValue(tester), isFalse);
    });

    testWidgets('with error reports switched on the switch is on', (
      tester,
    ) async {
      await pumpSignInStep(
        tester,
        flavor: Flavor.local,
        storedPreferences: {PreferenceKeys.crashReportingEnabled: true},
      );

      expect(crashReportingSwitchValue(tester), isTrue);
    });

    testWidgets(
      'switching error reports on before the sign-in stores it and starts crash reporting',
      (tester) async {
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.development,
          debugBuild: false,
        );

        await tapCrashReportingSwitch(tester);

        expect(crashReportingSwitchValue(tester), isTrue);
        expect(
          (await reopenPreferences()).getBool(
            PreferenceKeys.crashReportingEnabled,
          ),
          isTrue,
        );
        expect(
          (container.read(
            crashReporterProvider,
          ) as RecordingCrashReporter).calls,
          ['start development', 'user none'],
        );
      },
    );

    testWidgets(
      'switching error reports off before the sign-in stores it and stops crash reporting',
      (tester) async {
        final container = await pumpSignInStep(
          tester,
          flavor: Flavor.local,
          storedPreferences: {PreferenceKeys.crashReportingEnabled: true},
        );

        await tapCrashReportingSwitch(tester);

        expect(crashReportingSwitchValue(tester), isFalse);
        expect(
          (await reopenPreferences()).getBool(
            PreferenceKeys.crashReportingEnabled,
          ),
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
      'error reports switched on before the sign-in are on in the settings after it',
      (tester) async {
        final container = await pumpSignInStep(tester, flavor: Flavor.local);
        recordAuthenticationRequests(container);
        await tapCrashReportingSwitch(tester);
        await enterCredentials(tester);
        await tester.ensureVisible(submitButton());
        await tester.pump();
        await tester.tap(submitButton());
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip(germanTranslations.home.settingsTooltip),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(crashReportingSwitch(), 100);

        expect(find.byType(SettingsPage), findsOneWidget);
        expect(crashReportingSwitchValue(tester), isTrue);
      },
    );
  });
}
