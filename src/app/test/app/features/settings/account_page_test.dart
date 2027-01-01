import 'dart:async';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/confirmed_account_id_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/haptics/haptics_enabled_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/settings/account_page.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/settings/widgets/language_choice_sheet.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/providers/items/longer_deletion_undo_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_opened_times_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/checked_section_expanded_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'package:app/app/ui_kit/components/dialogs/async_text_input_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm.dart';
import 'package:app/app/ui_kit/components/lists/selectable_list_row.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../../helpers/account_profiles.dart';
import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/crash_reporter.dart';
import '../../../helpers/fakes/secure_storage.dart';
import '../../../helpers/input/settings_rows.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/pump/pump_app.dart';

// A restored session would first ask the API for its account.
final _confirmedAccount = confirmedAccountIdProvider.overrideWithBuild(
  (ref, notifier) => 'account',
);

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final translations = germanTranslations.settings;

  Future<ProviderContainer> openAccountPage(
    WidgetTester tester, {
    Map<String, Object> storedPreferences = const {},
    AccountProfile? profile = confirmedProfile,
    bool networkAvailable = true,
    List<Override> overrides = const [],
  }) async {
    final container = await pumpApp(
      tester,
      storedPreferences: storedPreferences,
      profile: profile,
      networkAvailable: networkAvailable,
      overrides: [_confirmedAccount, ...overrides],
      signedInAccount: const Account(id: 'account'),
    );
    await tester.tap(find.byTooltip(germanTranslations.home.settingsTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(translations.account.cardTitle));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> slideToDelete(WidgetTester tester) async {
    final slider = find.byType(SlideToConfirm);
    await tester.drag(slider, Offset(tester.getSize(slider).width, 0));
  }

  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  group('AccountPage', () {
    testWidgets(
      'shows changing the name first, then the language, the account ID, sign out and delete account last',
      (tester) async {
        await openAccountPage(tester);

        final tops = [
          for (final text in [
            translations.account.changeName,
            translations.language.section,
            translations.account.accountId,
            translations.account.signOut,
            translations.account.deleteAccount,
          ])
            tester.getTopLeft(find.text(text).first).dy,
        ];
        expect(tops, orderedEquals([...tops]..sort()));
      },
    );

    group('changing the name', () {
      final account = translations.account;

      ListTile nameRow(WidgetTester tester) => tester.widget<ListTile>(
        find.widgetWithText(ListTile, account.changeName),
      );

      Future<ProviderContainer> openDialog(WidgetTester tester) async {
        final container = await openAccountPage(
          tester,
          // The sync scheduler starts no timers in the background.
          overrides: [
            appForegroundProvider.overrideWithBuild((ref, notifier) => false),
          ],
        );
        await tapSettingsRow(tester, account.changeName);
        return container;
      }

      Future<void> save(WidgetTester tester, String name) async {
        await tester.enterText(find.byType(TextField), name);
        await tester.pump();
        await tester.tap(find.text(account.changeNameDialog.confirm));
        await tester.pumpAndSettle();
      }

      testWidgets('saving another name closes the dialog and shows it', (
        tester,
      ) async {
        final container = await openDialog(tester);
        final api = recordAuthenticationRequests(
          container,
          respondFromApi: (request) async => request.method == 'PUT'
              ? jsonResponse({
                  'id': 'account',
                  'displayName': 'Bea',
                  'displayNameConfirmed': true,
                })
              : ResponseBody.fromString('', 503),
        ).api;

        await save(tester, 'Bea');

        expect(api.requests.first.data, {'displayName': 'Bea'});
        expect(find.byType(AsyncTextInputDialog), findsNothing);
        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, account.changeName),
            matching: find.text('Bea'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('the reached limit of the day keeps the dialog open and '
          'names the next possible time in local time', (tester) async {
        final nextChangeAt = DateTime(2026, 12, 28, 1);
        final container = await openDialog(tester);
        recordAuthenticationRequests(
          container,
          respondFromApi: (_) async => jsonResponse({
            'type': '${apiProblemTypePrefix}display-name-change-limit-reached',
            'nextChangeAt': nextChangeAt.millisecondsSinceEpoch,
          }, statusCode: 409),
        );

        await save(tester, 'Bea');

        expect(find.textContaining('Montag, 01:00 Uhr'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Bea'), findsOneWidget);
      });

      testWidgets('offline the name stays visible and the row is disabled', (
        tester,
      ) async {
        await openAccountPage(tester, networkAvailable: false);

        expect(nameRow(tester).enabled, isFalse);
        expect(find.text(confirmedProfile.displayName), findsOneWidget);
        expect(find.text(account.changeNameOffline), findsOneWidget);
      });

      testWidgets('an unknown name disables the row with a hint', (
        tester,
      ) async {
        await openAccountPage(tester, profile: null);

        expect(nameRow(tester).enabled, isFalse);
        expect(find.text(account.nameUnknown), findsOneWidget);
      });
    });

    group('the account ID', () {
      testWidgets('offline a tap copies the ID and confirms it', (
        tester,
      ) async {
        await openAccountPage(tester, networkAvailable: false);
        final copiedTexts = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedTexts.add((call.arguments as Map)['text'] as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await tapSettingsRow(tester, translations.account.accountId);

        expect(copiedTexts, ['account']);
        expect(find.text(translations.account.accountIdCopied), findsOneWidget);
      });

      testWidgets('after a switch of the account only the new ID is shown', (
        tester,
      ) async {
        final container = await openAccountPage(
          tester,
          networkAvailable: false,
          overrides: [
            appForegroundProvider.overrideWithBuild((ref, notifier) => false),
          ],
        );

        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'other-account',
        );
        await tester.pumpAndSettle();

        expect(find.text('other-account'), findsOneWidget);
        expect(find.text('account'), findsNothing);
      });
    });

    testWidgets('the language row shows the current language', (tester) async {
      await openAccountPage(tester);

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
        await openAccountPage(tester);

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
        await openAccountPage(tester);
        await tester.ensureVisible(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Symbols.translate_rounded));
        await tester.pumpAndSettle();

        await tester.tap(find.text(translations.language.english));
        await tester.pumpAndSettle();

        expect(find.byType(LanguageChoiceSheet), findsNothing);
        expect(find.text('Account'), findsOneWidget);
        expect(find.text(translations.account.section), findsNothing);
        expect(
          find.descendant(
            of: find.widgetWithIcon(ListTile, Symbols.translate_rounded),
            matching: find.text('English'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('the back button returns to the settings page', (tester) async {
      await openAccountPage(tester);

      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      expect(find.byType(AccountPage), findsNothing);
      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets(
      'tapping sign out ends the session at auth, deletes the stored session, removes the crash reporting user and shows the onboarding page',
      (tester) async {
        final container = await openAccountPage(
          tester,
          storedPreferences: {PreferenceKeys.crashReportingEnabled: true},
        );
        final requests = recordAuthenticationRequests(container);

        await tapSettingsRow(tester, translations.account.signOut);

        final signOut = requests.auth.requests.single;
        expect(signOut.method, 'POST');
        expect(signOut.uri.path, signOutPath);
        expect(signOut.headers['Authorization'], 'Bearer $signedSessionToken');
        expect(await const FlutterSecureStorage().readAll(), isEmpty);
        expect(
          (container.read(
            crashReporterProvider,
          ) as RecordingCrashReporter).calls.last,
          'user none',
        );
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
    );

    testWidgets(
      'tapping sign out again while the sign-out request is pending shows a progress indicator and sends no second request',
      (tester) async {
        final container = await openAccountPage(tester);
        final pendingSignOut = Completer<ResponseBody>();
        final requests = recordAuthenticationRequests(
          container,
          respondFromAuth: (_) => pendingSignOut.future,
        );
        final row = find.text(translations.account.signOut);
        await tester.scrollUntilVisible(row, 100);
        await tester.ensureVisible(row);
        await tester.pump();

        await tester.tap(row);
        await tester.pump();
        await tester.tap(row);
        await tester.pump(const Duration(milliseconds: 100));

        expect(requests.auth.requests, hasLength(1));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        pendingSignOut.complete(jsonResponse({'success': true}));
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
    );

    for (final (scenario, respondFromAuth) in [
      (
        'auth being unreachable',
        (RequestOptions request) async => throw DioException.connectionError(
          requestOptions: request,
          reason: 'Connection refused',
        ),
      ),
      (
        'auth failing with 503',
        (RequestOptions request) async => ResponseBody.fromString('', 503),
      ),
    ]) {
      Future<ProviderContainer> tapSignOutWhileAuthFails(
        WidgetTester tester,
      ) async {
        final container = await openAccountPage(tester);
        recordAuthenticationRequests(
          container,
          respondFromAuth: respondFromAuth,
        );
        await tapSettingsRow(tester, translations.account.signOut);
        return container;
      }

      testWidgets(
        'tapping sign out with $scenario and canceling the dialog stays signed in on the account page and keeps the stored session',
        (tester) async {
          final container = await tapSignOutWhileAuthFails(tester);

          expect(
            find.text(translations.account.signOutOfflineDialog.title),
            findsOneWidget,
          );
          await tester.tap(
            find.text(translations.account.signOutOfflineDialog.cancel),
          );
          await tester.pumpAndSettle();

          expect(container.read(signedInAccountProvider), isNotNull);
          expect(
            await const FlutterSecureStorage().readAll(),
            storedSession('account'),
          );
          expect(find.byType(AccountPage), findsOneWidget);
        },
      );

      testWidgets(
        'tapping sign out with $scenario and confirming the dialog deletes the stored session and shows the onboarding page',
        (tester) async {
          await tapSignOutWhileAuthFails(tester);

          await tester.tap(
            find.text(translations.account.signOutOfflineDialog.confirm),
          );
          await tester.pumpAndSettle();

          expect(await const FlutterSecureStorage().readAll(), isEmpty);
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
      );
    }

    testWidgets(
      'confirming the sign-out on the device when the device cannot remove the stored session shows the failure popup and stays signed in on the account page',
      (tester) async {
        final container = await openAccountPage(tester);
        recordAuthenticationRequests(
          container,
          respondFromAuth: (_) async => ResponseBody.fromString('', 503),
        );
        FlutterSecureStorage.setMockInitialValues(
          FailingSecureStorage(
            storedSession('account'),
            failsToClear: true,
            failsToWrite: true,
          ),
        );
        await tapSettingsRow(tester, translations.account.signOut);

        await tester.tap(
          find.text(translations.account.signOutOfflineDialog.confirm),
        );
        await tester.pumpAndSettle();

        final failedDialog = translations.account.signOutFailedDialog;
        expect(find.text(failedDialog.title), findsOneWidget);
        expect(find.text(failedDialog.message), findsOneWidget);
        await tester.tap(find.text(failedDialog.confirm));
        await tester.pumpAndSettle();
        expect(find.text(failedDialog.title), findsNothing);
        expect(container.read(signedInAccountProvider), isNotNull);
        expect(find.byType(AccountPage), findsOneWidget);
      },
    );

    group('deleting the account', () {
      late final Translations englishTranslations;
      final storedPreferencesBeforeDeletion = {
        PreferenceKeys.appLanguage: 'english',
        PreferenceKeys.themeMode: 'dark',
        PreferenceKeys.shoppingListCheckedExpanded: true,
        PreferenceKeys.shoppingListCollapsedCategories: ['dairy'],
        PreferenceKeys.lastOpenedShoppingListId: 'list-id',
        PreferenceKeys.shoppingListOpenedTimes: '{"list-id":1}',
        PreferenceKeys.hapticsEnabled: false,
        PreferenceKeys.longerDeletionUndo: true,
      };

      setUpAll(() async => englishTranslations = await AppLocale.en.build());

      /// Keeps the purchase providers alive like startApp, so their request
      /// for the account id is over before a test records the deletion.
      Future<void> startPurchases(
        WidgetTester tester,
        ProviderContainer container,
      ) async {
        recordAuthenticationRequests(
          container,
          respondFromApi: (_) async => jsonResponse({'id': 'account'}),
        );
        container
          ..listen(purchasesAccountProvider, (_, _) {})
          ..listen(purchaseReporterProvider, (_, _) {});
        await tester.pumpAndSettle();
        expect(container.read(confirmedAccountIdProvider), 'account');
      }

      Future<ProviderContainer> openAccountPageWithStoredPreferences(
        WidgetTester tester, {
        required bool isCrashReportingEnabled,
      }) async {
        addTearDown(() => AppHaptics.enabled = true);
        final container = await pumpApp(
          tester,
          storedPreferences: {
            PreferenceKeys.crashReportingEnabled: isCrashReportingEnabled,
            ...storedPreferencesBeforeDeletion,
          },
          signedInAccount: const Account(id: 'account'),
          overrides: [_confirmedAccount],
        );
        await startPurchases(tester, container);
        await tester.tap(
          find.byTooltip(englishTranslations.home.settingsTooltip),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(englishTranslations.settings.account.cardTitle),
        );
        await tester.pumpAndSettle();
        return container;
      }

      Future<void> confirmDeletion(WidgetTester tester) async {
        final account = englishTranslations.settings.account;
        await tapSettingsRow(tester, account.deleteAccount);
        await slideToDelete(tester);
        await tester.pumpAndSettle();
      }

      Future<void> expectDeviceDataRemovedOnOnboarding(
        WidgetTester tester, {
        required bool isCrashReportingEnabled,
      }) async {
        expect(await const FlutterSecureStorage().readAll(), isEmpty);
        final storedPreferences = await reopenPreferences();
        expect(storedPreferences.keys, {
          PreferenceKeys.appLanguage,
          PreferenceKeys.crashReportingEnabled,
          PreferenceKeys.installed,
        });
        expect(
          storedPreferences.getString(PreferenceKeys.appLanguage),
          'english',
        );
        expect(
          storedPreferences.getBool(PreferenceKeys.crashReportingEnabled),
          isCrashReportingEnabled,
        );
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.system,
        );
        expect(LocaleSettings.currentLocale, AppLocale.en);
      }

      testWidgets(
        'tapping delete account and canceling the dialog sends no request and stays signed in on the account page',
        (tester) async {
          final container = await openAccountPage(tester);
          await startPurchases(tester, container);
          final requests = recordAuthenticationRequests(container);

          await tapSettingsRow(tester, translations.account.deleteAccount);

          expect(
            find.text(translations.account.deleteDialog.message),
            findsOneWidget,
          );
          await tester.tap(find.text(translations.account.deleteDialog.cancel));
          await tester.pumpAndSettle();

          expect(requests.api.requests, isEmpty);
          expect(container.read(signedInAccountProvider), isNotNull);
          expect(find.byType(AccountPage), findsOneWidget);
        },
      );

      testWidgets(
        'sliding only partway and releasing sends no request, keeps the dialog open and stays signed in',
        (tester) async {
          final container = await openAccountPage(tester);
          await startPurchases(tester, container);
          final requests = recordAuthenticationRequests(container);
          await tapSettingsRow(tester, translations.account.deleteAccount);

          final slider = find.byType(SlideToConfirm);
          await tester.drag(
            slider,
            Offset(tester.getSize(slider).width / 3, 0),
          );
          await tester.pumpAndSettle();

          expect(requests.api.requests, isEmpty);
          expect(
            find.text(translations.account.deleteDialog.message),
            findsOneWidget,
          );
          expect(container.read(signedInAccountProvider), isNotNull);
        },
      );

      testWidgets(
        'confirming the deletion deletes the account at the API, removes the device data except the language, the crash reporting consent and the installation marker, removes the crash reporting user and shows the onboarding page',
        (tester) async {
          final container = await openAccountPageWithStoredPreferences(
            tester,
            isCrashReportingEnabled: true,
          );
          final requests = recordAuthenticationRequests(
            container,
            respondFromApi: (_) async => ResponseBody.fromString('', 204),
          );
          expect(container.read(checkedSectionExpandedProvider), isTrue);
          expect(container.read(collapsedShoppingCategoriesProvider), {
            MarketCategory.dairy,
          });
          expect(container.read(shoppingListOpenedTimesProvider), isNotEmpty);
          expect(container.read(longerDeletionUndoProvider), isTrue);
          expect(container.read(hapticsEnabledProvider), isFalse);

          await confirmDeletion(tester);

          expect(container.read(checkedSectionExpandedProvider), isFalse);
          expect(container.read(collapsedShoppingCategoriesProvider), isEmpty);
          expect(container.read(shoppingListOpenedTimesProvider), isEmpty);
          expect(container.read(longerDeletionUndoProvider), isFalse);
          expect(AppHaptics.enabled, isTrue);
          final deletion = requests.api.requests.single;
          expect(deletion.method, 'DELETE');
          expect(deletion.uri.path, '/v1/users/me');
          expect(
            deletion.headers['Authorization'],
            'Bearer $issuedJsonWebToken',
          );
          await expectDeviceDataRemovedOnOnboarding(
            tester,
            isCrashReportingEnabled: true,
          );
          expect(
            (container.read(
              crashReporterProvider,
            ) as RecordingCrashReporter).calls.last,
            'user none',
          );
        },
      );

      testWidgets(
        'confirming the deletion when auth rejects the session on the token renewal removes the device data except the language, the crash reporting opt-out and the installation marker and shows the onboarding page',
        (tester) async {
          final container = await openAccountPageWithStoredPreferences(
            tester,
            isCrashReportingEnabled: false,
          );
          recordAuthenticationRequests(
            container,
            respondFromAuth: (request) async => request.uri.path == tokenPath
                ? ResponseBody.fromString('', 401)
                : await respondAsAuth(request),
            respondFromApi: (_) async => ResponseBody.fromString('', 401),
          );

          await confirmDeletion(tester);

          expect(container.read(signedInAccountProvider), isNull);
          await expectDeviceDataRemovedOnOnboarding(
            tester,
            isCrashReportingEnabled: false,
          );
        },
      );

      testWidgets(
        'failing deletion shows the error dialog and keeps the account and the device data, confirming again deletes the account',
        (tester) async {
          final container = await openAccountPageWithStoredPreferences(
            tester,
            isCrashReportingEnabled: false,
          );
          var deletionAttempts = 0;
          final requests = recordAuthenticationRequests(
            container,
            respondFromApi: (_) async => ++deletionAttempts == 1
                ? jsonResponse(const {'status': 502}, statusCode: 502)
                : ResponseBody.fromString('', 204),
          );

          await confirmDeletion(tester);

          expect(find.text(englishTranslations.apiError.title), findsOneWidget);
          expect(container.read(signedInAccountProvider), isNotNull);
          expect(
            await const FlutterSecureStorage().readAll(),
            storedSession('account'),
          );
          expect((await reopenPreferences()).keys, {
            PreferenceKeys.installed,
            PreferenceKeys.crashReportingEnabled,
            ...storedPreferencesBeforeDeletion.keys,
          });
          await tester.tap(find.text(englishTranslations.apiError.close));
          await tester.pumpAndSettle();
          expect(find.byType(AccountPage), findsOneWidget);

          await confirmDeletion(tester);

          expect(requests.api.requests, hasLength(2));
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
      );

      testWidgets(
        'tapping delete account again while the deletion is pending shows a progress indicator and sends no second request',
        (tester) async {
          final container = await openAccountPage(tester);
          await startPurchases(tester, container);
          final pendingDeletion = Completer<ResponseBody>();
          final requests = recordAuthenticationRequests(
            container,
            respondFromApi: (_) => pendingDeletion.future,
          );
          await tapSettingsRow(tester, translations.account.deleteAccount);
          await slideToDelete(tester);
          await tester.pump(const Duration(seconds: 1));

          await tester.tap(find.text(translations.account.deleteAccount));
          await tester.pump(const Duration(seconds: 1));

          expect(requests.api.requests, hasLength(1));
          expect(find.byType(Dialog), findsNothing);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          pendingDeletion.complete(ResponseBody.fromString('', 204));
          await tester.pumpAndSettle();
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
      );

      Future<void> deleteAccountInDevelopment(
        WidgetTester tester, {
        Future<ResponseBody> Function(RequestOptions request) respondFromAuth =
            respondAsAuth,
        required ResponseBody deletionResponse,
      }) async {
        final container = await pumpApp(
          tester,
          flavor: Flavor.development,
          signedInAccount: const Account(id: 'account'),
          overrides: [_confirmedAccount],
        );
        await startPurchases(tester, container);
        await tester.tap(
          find.byTooltip(germanTranslations.home.settingsTooltip),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(translations.account.cardTitle));
        await tester.pumpAndSettle();
        recordAuthenticationRequests(
          container,
          respondFromAuth: respondFromAuth,
          respondFromApi: (_) async => deletionResponse,
        );
        await tapSettingsRow(tester, translations.account.deleteAccount);
        await slideToDelete(tester);
        await tester.pumpAndSettle();
      }

      testWidgets(
        'a deletion whose Apple revocation failed shows the notice to disconnect Sign in with Apple over the onboarding page',
        (tester) async {
          await deleteAccountInDevelopment(
            tester,
            deletionResponse: jsonResponse({'appleRevocationFailed': true}),
          );

          final notice = translations.account.appleDisconnectDialog;
          expect(find.text(notice.message), findsOneWidget);
          await tester.tap(find.text(notice.confirm));
          await tester.pumpAndSettle();
          expect(find.text(notice.message), findsNothing);
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.iOS,
          TargetPlatform.android,
        }),
      );

      for (final (scenario, respondFromAuth, deletionStatusCode) in [
        ('answered with 204', respondAsAuth, 204),
        (
          'whose session auth rejects',
          (RequestOptions request) async => ResponseBody.fromString('', 401),
          401,
        ),
      ]) {
        testWidgets(
          'a deletion $scenario shows no notice to disconnect Sign in with Apple on iOS',
          (tester) async {
            await deleteAccountInDevelopment(
              tester,
              respondFromAuth: respondFromAuth,
              deletionResponse: ResponseBody.fromString('', deletionStatusCode),
            );

            expect(
              find.text(translations.account.appleDisconnectDialog.message),
              findsNothing,
            );
            expect(find.byType(OnboardingPage), findsOneWidget);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.iOS),
        );
      }

      testWidgets(
        'leaving and reopening the account page while the deletion is pending keeps sign out and delete account disabled',
        (tester) async {
          final container = await openAccountPage(tester);
          await startPurchases(tester, container);
          final pendingDeletion = Completer<ResponseBody>();
          recordAuthenticationRequests(
            container,
            respondFromApi: (_) => pendingDeletion.future,
          );
          await tapSettingsRow(tester, translations.account.deleteAccount);
          await slideToDelete(tester);
          await tester.pump(const Duration(seconds: 1));

          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(AccountPage), findsNothing);
          await tester.tap(find.text(translations.account.cardTitle));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.scrollUntilVisible(
            find.text(translations.account.deleteAccount),
            100,
          );

          for (final label in [
            translations.account.signOut,
            translations.account.deleteAccount,
          ]) {
            expect(
              tester
                  .widget<ListTile>(find.widgetWithText(ListTile, label))
                  .onTap,
              isNull,
            );
          }
          pendingDeletion.complete(ResponseBody.fromString('', 204));
          await tester.pumpAndSettle();
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
      );
    });
  });
}
