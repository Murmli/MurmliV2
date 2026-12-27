import 'dart:async';
import 'dart:io';

import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/onboarding/display_name_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/account_profiles.dart';
import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/http_client_adapter.dart';
import '../../../helpers/pump/pump_app.dart';

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final translations = germanTranslations.onboarding.displayName;
  final errors = germanTranslations.displayName.errors;

  // The sync scheduler starts no timers in the background.
  final inBackground = appForegroundProvider.overrideWithBuild(
    (ref, notifier) => false,
  );

  ResponseBody userNamed(String name, {required bool confirmed}) =>
      jsonResponse({
        'id': accountId,
        'displayName': name,
        'displayNameConfirmed': confirmed,
      });

  Future<ProviderContainer> pumpNameStep(WidgetTester tester) => pumpApp(
    tester,
    signedInAccount: const Account(id: 'account'),
    profile: unconfirmedProfile,
    overrides: [inBackground],
  );

  RecordingHttpClientAdapter answerChange(
    ProviderContainer container,
    Future<ResponseBody> Function() answer,
  ) => recordAuthenticationRequests(
    container,
    respondFromApi: (request) async =>
        request.uri.path == '/v1/users/me/display-name'
        ? await answer()
        : ResponseBody.fromString('', 503),
  ).api;

  Iterable<RequestOptions> changesIn(RecordingHttpClientAdapter api) =>
      api.requests.where((request) => request.method == 'PUT');

  Future<void> confirmOnAnotherDevice(
    WidgetTester tester,
    ProviderContainer container,
  ) => tester.runAsync(() {
    final database = container.read(appDatabaseProvider);
    return database
        .into(database.accountProfiles)
        .insertOnConflictUpdate(
          AccountProfilesCompanion.insert(
            scopeId: 'personal',
            displayName: confirmedProfile.displayName,
            displayNameConfirmed: confirmedProfile.displayNameConfirmed,
          ),
        );
  });

  Finder confirmButton() => find.byType(FilledButton);

  Future<void> tapConfirm(WidgetTester tester) async {
    await tester.tap(confirmButton());
    await tester.pumpAndSettle();
  }

  group('DisplayNamePage', () {
    testWidgets('a new account sees the random name right after the sign-in '
        'and gets home by confirming it', (tester) async {
      final container = await pumpApp(
        tester,
        flavor: Flavor.local,
        overrides: [inBackground],
      );
      final api = recordAuthenticationRequests(
        container,
        respondFromApi: (request) async => switch (request.uri.path) {
          '/v1/users/me' => userNamed('Murmli 1', confirmed: false),
          '/v1/users/me/display-name' => userNamed('Murmli 1', confirmed: true),
          _ => ResponseBody.fromString('', 503),
        },
      ).api;
      final onboarding = germanTranslations.onboarding;
      await tester.tap(find.text(onboarding.getStarted));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, onboarding.emailSignIn.email),
        signInEmail,
      );
      await tester.enterText(
        find.widgetWithText(TextField, onboarding.emailSignIn.password),
        signInPassword,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.byType(OnboardingPage), findsNothing);
      expect(find.widgetWithText(TextField, 'Murmli 1'), findsOneWidget);

      await tapConfirm(tester);

      expect(changesIn(api).single.data, {'displayName': 'Murmli 1'});
      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(DisplayNamePage), findsNothing);
    });

    testWidgets('a changed name is sent trimmed', (tester) async {
      final api = answerChange(
        await pumpNameStep(tester),
        () async => userNamed('Anna', confirmed: true),
      );

      await tester.enterText(find.byType(TextField), ' Anna ');
      await tester.pump();
      await tapConfirm(tester);

      expect(changesIn(api).single.data, {'displayName': 'Anna'});
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('two quick taps send one request', (tester) async {
      final answer = Completer<ResponseBody>();
      final api = answerChange(await pumpNameStep(tester), () => answer.future);

      await tester.tap(confirmButton());
      await tester.tap(confirmButton());
      await tester.pump(const Duration(seconds: 1));

      expect(changesIn(api), hasLength(1));
      answer.complete(userNamed('Murmli 1', confirmed: true));
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('an empty field cannot be submitted', (tester) async {
      await pumpNameStep(tester);

      await tester.enterText(find.byType(TextField), '  ');
      await tester.pump();

      expect(tester.widget<FilledButton>(confirmButton()).onPressed, isNull);
    });

    testWidgets('a rejected name shows its reason until the text is edited', (
      tester,
    ) async {
      answerChange(
        await pumpNameStep(tester),
        () async => jsonResponse({
          'type': '${apiProblemTypePrefix}display-name-invalid',
          'reason': 'invalidCharacters',
        }, statusCode: 400),
      );
      await tester.enterText(find.byType(TextField), 'A\u200Bnna');
      await tester.pump();

      await tapConfirm(tester);

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.text(errors.invalidCharacters), findsOneWidget);
      expect(find.text('A\u200Bnna'), findsOneWidget);
      expect(
        find.text(germanTranslations.settings.account.signOut),
        findsNothing,
      );

      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.pump();
      expect(find.text(errors.invalidCharacters), findsNothing);
    });

    testWidgets('an unreachable server shows the message at the field, no '
        'dialog, and offers to sign out', (tester) async {
      answerChange(
        await pumpNameStep(tester),
        () async => throw const SocketException('offline'),
      );

      await tapConfirm(tester);

      expect(find.text(errors.unreachable), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);

      await tester.tap(find.text(germanTranslations.settings.account.signOut));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingPage), findsOneWidget);
    });

    testWidgets('losing the network offers the way into the app', (
      tester,
    ) async {
      final container = await pumpNameStep(tester);
      expect(find.text(translations.continueOffline), findsNothing);

      container.read(networkAvailableProvider.notifier).state = false;
      await tester.pumpAndSettle();
      expect(find.byType(DisplayNamePage), findsOneWidget);
      await tester.tap(find.text(translations.continueOffline));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('a name confirmed on another device leads home', (
      tester,
    ) async {
      final container = await pumpNameStep(tester);

      await confirmOnAnotherDevice(tester, container);
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(DisplayNamePage), findsNothing);
    });

    testWidgets('a name confirmed on another device while the submission runs '
        'leads home when the submission fails', (tester) async {
      final container = await pumpNameStep(tester);
      final answer = Completer<ResponseBody>();
      answerChange(container, () => answer.future);
      await tester.tap(confirmButton());
      await tester.pump(const Duration(seconds: 1));
      await confirmOnAnotherDevice(tester, container);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DisplayNamePage), findsOneWidget);

      answer.completeError(const SocketException('offline'));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(DisplayNamePage), findsNothing);
    });

    testWidgets(
      'the system back does not lead into the app',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await pumpNameStep(tester);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(DisplayNamePage), findsOneWidget);
        expect(find.byType(HomePage), findsNothing);
      },
    );
  });
}
