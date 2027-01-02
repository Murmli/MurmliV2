import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/confirmed_account_id_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/settings/account_page.dart';
import 'package:app/app/features/settings/providers/external_url_launcher_provider.dart';
import 'package:app/app/features/settings/views/subscription_deletion_notice_view.dart';
import 'package:app/app/features/settings/widgets/account/account_deletion_section.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm.dart';
import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/http_client_adapter.dart';
import '../../../helpers/fakes/purchases_gateway.dart';
import '../../../helpers/input/settings_rows.dart';
import '../../../helpers/pump/pump_app.dart';

final _now = DateTime.utc(2026, 12, 10, 12);
const _appStoreAddress = 'https://apps.apple.com/account/subscriptions';
const _googlePlayAddress =
    'https://play.google.com/store/account/subscriptions';
const _mobilePlatforms = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});
final _onIos = TargetPlatformVariant.only(TargetPlatform.iOS);
final _onAndroid = TargetPlatformVariant.only(TargetPlatform.android);

CustomerSubscription _subscriptions(
  Set<SubscriptionStore> stores, {
  bool isCancelled = false,
}) => CustomerSubscription(
  requestedAt: _now,
  subscriptions: [
    for (final store in stores)
      StoreSubscription(
        store: store,
        endsAt: _now.add(const Duration(days: 10)),
        isCancelled: isCancelled,
      ),
  ],
);

final _appStoreSubscription = _subscriptions({SubscriptionStore.appStore});
final _googlePlaySubscription = _subscriptions({SubscriptionStore.googlePlay});
final _bothSubscriptions = _subscriptions({
  SubscriptionStore.appStore,
  SubscriptionStore.googlePlay,
});
final _cancelledSubscription = _subscriptions({
  SubscriptionStore.appStore,
}, isCancelled: true);

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final account = germanTranslations.settings.account;
  final notice = account.subscriptionNotice;
  final confirmation = account.deleteDialog;
  final confirmationTexts = confirmation.subscriptionMessages;

  late FakePurchasesGateway gateway;
  late List<Uri> launched;
  late ExternalUrlLauncher launch;
  late RecordingHttpClientAdapter api;

  setUp(() {
    gateway = FakePurchasesGateway();
    launched = [];
    launch = (_) async => true;
  });

  Future<ProviderContainer> openAccountPage(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      signedInAccount: const Account(id: 'account'),
      clock: Clock.fixed(_now),
      purchasesGateway: gateway,
      overrides: [
        confirmedAccountIdProvider.overrideWithBuild(
          (ref, notifier) => 'account',
        ),
        externalUrlLauncherProvider.overrideWithValue((uri) {
          launched.add(uri);
          return launch(uri);
        }),
      ],
    );
    await tester.tap(find.byTooltip(germanTranslations.home.settingsTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(account.cardTitle));
    await tester.pumpAndSettle();
    api = recordAuthenticationRequests(
      container,
      respondFromApi: (_) async => ResponseBody.fromString('', 204),
    ).api;
    return container;
  }

  Future<ProviderContainer> tapDeleteAccount(
    WidgetTester tester, {
    CustomerSubscription? subscription,
  }) async {
    if (subscription != null) {
      gateway.subscription = subscription;
    }
    final container = await openAccountPage(tester);
    await tapSettingsRow(tester, account.deleteAccount);
    return container;
  }

  Future<void> tapAndSettle(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> slideToDelete(WidgetTester tester) async {
    final slider = find.byType(SlideToConfirm);
    await tester.drag(slider, Offset(tester.getSize(slider).width, 0));
    await tester.pumpAndSettle();
  }

  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<Completer<void>> continueWithPendingRead(WidgetTester tester) async {
    final pendingRead = gateway.pendingFreshRead = Completer<void>();
    await tester.tap(find.text(notice.continueToDeletion));
    await pumpTransition(tester);
    return pendingRead;
  }

  ListTile deletionRow(WidgetTester tester) => tester.widget<ListTile>(
    find.widgetWithText(ListTile, account.deleteAccount),
  );

  int freshReadCount() =>
      gateway.calls.where((call) => call == 'read fresh').length;

  void expectNotice(String title, String message, {required bool canManage}) {
    expect(find.text(title), findsOneWidget);
    expect(find.text(message), findsOneWidget);
    expect(find.text(notice.manage), canManage ? findsOneWidget : findsNothing);
    expect(find.byType(SlideToConfirmDialog), findsNothing);
  }

  void expectConfirmation([String? subscriptionMessage]) {
    expect(find.byType(SubscriptionDeletionNoticeView), findsNothing);
    expect(
      find.text(
        subscriptionMessage == null
            ? confirmation.message
            : '${confirmation.message}\n\n$subscriptionMessage',
      ),
      findsOneWidget,
    );
  }

  void expectNoDialog() => expect(find.byType(Dialog), findsNothing);

  group('deleting the account with a subscription', () {
    for (final (
          scenario,
          subscription,
          platform,
          title,
          message,
          address,
          confirmationText,
        )
        in [
          (
            'an App Store subscription on iOS',
            _appStoreSubscription,
            _onIos,
            notice.title,
            notice.appStoreOnThisDevice,
            _appStoreAddress,
            confirmationTexts.appStore,
          ),
          (
            'a Google Play subscription on Android',
            _googlePlaySubscription,
            _onAndroid,
            notice.title,
            notice.googlePlayOnThisDevice,
            _googlePlayAddress,
            confirmationTexts.googlePlay,
          ),
          (
            'subscriptions in both stores on iOS',
            _bothSubscriptions,
            _onIos,
            notice.titleBoth,
            notice.bothWithAppStoreOnThisDevice,
            _appStoreAddress,
            confirmationTexts.both,
          ),
          (
            'subscriptions in both stores on Android',
            _bothSubscriptions,
            _onAndroid,
            notice.titleBoth,
            notice.bothWithGooglePlayOnThisDevice,
            _googlePlayAddress,
            confirmationTexts.both,
          ),
        ]) {
      testWidgets(
        '$scenario: the notice opens the store of the device and stays open, continuing shows the matching confirmation',
        (tester) async {
          await tapDeleteAccount(tester, subscription: subscription);
          expectNotice(title, message, canManage: true);

          await tapAndSettle(tester, notice.manage);
          expect(launched, [Uri.parse(address)]);
          expectNotice(title, message, canManage: true);

          await tapAndSettle(tester, notice.continueToDeletion);
          expectConfirmation(confirmationText);
        },
        variant: platform,
      );
    }

    for (final (scenario, subscription, platform, message, confirmationText)
        in [
          (
            'an App Store subscription on Android',
            _appStoreSubscription,
            _onAndroid,
            notice.appStoreElsewhere,
            confirmationTexts.appStore,
          ),
          (
            'a Google Play subscription on iOS',
            _googlePlaySubscription,
            _onIos,
            notice.googlePlayElsewhere,
            confirmationTexts.googlePlay,
          ),
        ]) {
      testWidgets(
        '$scenario: the notice names the place to cancel without a way to manage it, continuing shows the matching confirmation',
        (tester) async {
          await tapDeleteAccount(tester, subscription: subscription);
          expectNotice(notice.title, message, canManage: false);

          await tapAndSettle(tester, notice.continueToDeletion);
          expectConfirmation(confirmationText);
        },
        variant: platform,
      );
    }

    testWidgets(
      'without a subscription the confirmation appears at once with its usual text',
      (tester) async {
        await tapDeleteAccount(tester);

        expectConfirmation();
      },
      variant: _mobilePlatforms,
    );

    testWidgets(
      'with a cancelled subscription the confirmation appears at once with the text for it',
      (tester) async {
        await tapDeleteAccount(tester, subscription: _cancelledSubscription);

        expectConfirmation(confirmationTexts.cancelled);
      },
      variant: _mobilePlatforms,
    );

    testWidgets(
      'a failed read shows the notice with both stores and the confirmation for it, and the deletion goes through',
      (tester) async {
        gateway.failure = const PurchasesFailure('networkError');
        await tapDeleteAccount(tester);
        expectNotice(
          notice.titleUndetermined,
          notice.undetermined,
          canManage: false,
        );

        await tapAndSettle(tester, notice.continueToDeletion);
        expectConfirmation(confirmationTexts.undetermined);

        await slideToDelete(tester);
        expect(api.requests.single.method, 'DELETE');
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
      variant: _mobilePlatforms,
    );

    testWidgets(
      'a cancellation reported while the notice is open leads to the confirmation for a cancelled subscription',
      (tester) async {
        await tapDeleteAccount(tester, subscription: _appStoreSubscription);
        gateway.freshSubscription = _cancelledSubscription;

        await tapAndSettle(tester, notice.continueToDeletion);

        expectConfirmation(confirmationTexts.cancelled);
      },
    );

    testWidgets(
      'when only the repeated read finds a renewing subscription the confirmation follows without a second notice',
      (tester) async {
        gateway.failure = const PurchasesFailure('networkError');
        await tapDeleteAccount(tester);
        expectNotice(
          notice.titleUndetermined,
          notice.undetermined,
          canManage: false,
        );
        gateway
          ..failure = null
          ..freshSubscription = _googlePlaySubscription;

        await tapAndSettle(tester, notice.continueToDeletion);

        expectConfirmation(confirmationTexts.googlePlay);
      },
    );

    testWidgets(
      'while reading the row shows progress and takes no second tap, afterwards it is usable again',
      (tester) async {
        await openAccountPage(tester);
        final row = find.text(account.deleteAccount);
        await tester.scrollUntilVisible(row, 100);
        await tester.ensureVisible(row);
        await tester.pump();
        final pendingRead = gateway.pendingFreshRead = Completer<void>();

        await tester.tap(row);
        await pumpTransition(tester);
        await tester.tap(row);
        await pumpTransition(tester);

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(deletionRow(tester).onTap, isNull);
        expect(freshReadCount(), 1);
        expectNoDialog();

        pendingRead.complete();
        await tester.pumpAndSettle();
        expectConfirmation();
        await tapAndSettle(tester, confirmation.cancel);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(deletionRow(tester).onTap, isNotNull);
      },
    );

    testWidgets(
      'continuing keeps the notice open until the read is done and takes no second tap',
      (tester) async {
        await tapDeleteAccount(tester, subscription: _googlePlaySubscription);
        final readsBefore = freshReadCount();

        final pendingRead = await continueWithPendingRead(tester);
        expect(find.text(notice.continueToDeletion), findsNothing);
        await tester.tap(find.bySemanticsLabel(notice.checking));
        await pumpTransition(tester);

        expect(find.byType(SubscriptionDeletionNoticeView), findsOneWidget);
        expect(freshReadCount(), readsBefore + 1);

        pendingRead.complete();
        await tester.pumpAndSettle();
        expectConfirmation(confirmationTexts.googlePlay);
      },
    );

    testWidgets('canceling the notice sends no request and keeps the account', (
      tester,
    ) async {
      final container = await tapDeleteAccount(
        tester,
        subscription: _appStoreSubscription,
      );
      expect(find.byType(SubscriptionDeletionNoticeView), findsOneWidget);

      await tapAndSettle(tester, notice.cancel);

      expectNoDialog();
      expect(api.requests, isEmpty);
      expect(container.read(signedInAccountProvider), isNotNull);
      expect(find.byType(AccountPage), findsOneWidget);
    });

    for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
      ('canceling', (tester) => tester.tap(find.text(notice.cancel))),
      ('the back gesture', (tester) => tester.binding.handlePopRoute()),
      ('tapping the barrier', (tester) => tester.tapAt(const Offset(5, 5))),
    ]) {
      testWidgets(
        '$way during the repeated read closes the notice, and no confirmation follows',
        (tester) async {
          await tapDeleteAccount(tester, subscription: _googlePlaySubscription);
          final pendingRead = await continueWithPendingRead(tester);

          await close(tester);
          pendingRead.complete();
          await tester.pumpAndSettle();

          expectNoDialog();
          expect(api.requests, isEmpty);
          expect(find.byType(AccountPage), findsOneWidget);
        },
      );
    }

    for (final (scenario, failingLaunch) in <(String, ExternalUrlLauncher)>[
      ('does not open', (_) async => false),
      (
        'throws',
        (_) async => throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
      ),
    ]) {
      testWidgets(
        'when the management of subscriptions $scenario a message explains the way by hand and the notice stays open',
        (tester) async {
          launch = failingLaunch;
          await tapDeleteAccount(tester, subscription: _bothSubscriptions);

          await tapAndSettle(tester, notice.manage);

          final message = notice.manageFailedDialog;
          expect(find.text(message.title), findsOneWidget);
          expect(
            find.text(
              debugDefaultTargetPlatformOverride == TargetPlatform.iOS
                  ? message.appStore
                  : message.googlePlay,
            ),
            findsOneWidget,
          );
          await tapAndSettle(tester, message.confirm);
          expect(find.byType(MessageDialog), findsNothing);
          expect(find.byType(SubscriptionDeletionNoticeView), findsOneWidget);
        },
        variant: _mobilePlatforms,
      );
    }

    testWidgets(
      'a read that ends below the message about the management waits for the message before the confirmation',
      (tester) async {
        launch = (_) async => false;
        await tapDeleteAccount(tester, subscription: _googlePlaySubscription);
        final pendingRead = await continueWithPendingRead(tester);
        await tester.tap(find.text(notice.manage));
        await pumpTransition(tester);

        pendingRead.complete();
        await pumpTransition(tester);
        expect(find.byType(MessageDialog), findsOneWidget);
        expect(find.byType(SlideToConfirmDialog), findsNothing);

        await tester.tap(find.text(notice.manageFailedDialog.confirm));
        await tester.pumpAndSettle();
        expectConfirmation(confirmationTexts.googlePlay);
      },
    );

    for (final (scenario, nextAccount) in [
      ('the session ends', null),
      ('another account signs in', const Account(id: 'other-account')),
    ]) {
      testWidgets('when $scenario while reading no dialog appears', (
        tester,
      ) async {
        gateway
          ..subscription = _googlePlaySubscription
          ..pendingFreshRead = Completer<void>();
        final container = await openAccountPage(tester);
        final row = find.text(account.deleteAccount);
        await tester.scrollUntilVisible(row, 100);
        await tester.ensureVisible(row);
        await tester.pump();
        await tester.tap(row);
        await pumpTransition(tester);

        container.read(signedInAccountProvider.notifier).state = nextAccount;
        gateway.pendingFreshRead!.complete();
        await tester.pumpAndSettle();

        expectNoDialog();
        expect(api.requests, isEmpty);
      });
    }

    testWidgets(
      'when another account signs in while the notice is open continuing shows no confirmation',
      (tester) async {
        final container = await tapDeleteAccount(
          tester,
          subscription: _googlePlaySubscription,
        );
        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'other-account',
        );
        await tester.pumpAndSettle();

        await tapAndSettle(tester, notice.continueToDeletion);

        expectNoDialog();
        expect(api.requests, isEmpty);
      },
    );

    testWidgets(
      'when another account signs in while the confirmation is open sliding sends no request',
      (tester) async {
        final container = await tapDeleteAccount(tester);
        container.read(signedInAccountProvider.notifier).state = const Account(
          id: 'other-account',
        );
        await tester.pumpAndSettle();

        await slideToDelete(tester);

        expectNoDialog();
        expect(api.requests, isEmpty);
      },
    );

    testWidgets(
      'a confirmed deletion goes through when the row is gone by then',
      (tester) async {
        final container = await openAccountPage(tester);
        Future<void> pumpBody(Widget body) => tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TranslationProvider(
              child: MaterialApp(
                theme: AppTheme.light,
                home: Scaffold(body: body),
              ),
            ),
          ),
        );
        await pumpBody(const AccountDeletionSection());
        await tester.pumpAndSettle();
        await tapAndSettle(tester, account.deleteAccount);
        await pumpBody(const SizedBox());
        await tester.pumpAndSettle();
        expect(
          find.byType(AccountDeletionSection, skipOffstage: false),
          findsNothing,
        );

        await slideToDelete(tester);

        expect(api.requests.single.method, 'DELETE');
      },
    );

    for (final (platform, subscription) in [
      (_onIos, _googlePlaySubscription),
      (_onAndroid, _bothSubscriptions),
    ]) {
      testWidgets(
        'on a narrow screen with large text notice and confirmation fit and stay usable',
        (tester) async {
          gateway.subscription = subscription;
          final container = await openAccountPage(tester);
          tester.view
            ..physicalSize = const Size(320, 640)
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          // The other rows of the page do not fit this size.
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: TranslationProvider(
                child: MaterialApp(
                  theme: AppTheme.light,
                  home: const Scaffold(body: AccountDeletionSection()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tapAndSettle(tester, account.deleteAccount);
          expect(find.byType(SubscriptionDeletionNoticeView), findsOneWidget);

          await tapAndSettle(tester, notice.continueToDeletion);
          await tester.ensureVisible(find.byType(SlideToConfirm));
          await tester.pumpAndSettle();

          expect(find.byType(SlideToConfirmDialog), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        variant: platform,
      );
    }
  });
}
