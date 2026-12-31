import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway_provider.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/fakes/purchases_gateway.dart';
import '../../../../../helpers/pump/pump_app.dart';
import '../../credits_test_setup.dart' show Answer;

const _requestDate = '2026-12-10T12:00:00Z';
final requestedAt = DateTime.parse(_requestDate);
const storeTransaction = StoreTransaction(
  'transaction',
  'product',
  _requestDate,
);
final noticeTexts = AppLocale.de.buildSync().credits.subscription.notices;

CustomerInfo customerInfo({String requestDate = _requestDate}) => CustomerInfo(
  const EntitlementInfos({}, {}),
  const {},
  const [],
  const [],
  const [],
  _requestDate,
  'account',
  const {},
  requestDate,
);

PurchasesError purchasesError(PurchasesErrorCode code) =>
    PurchasesError(code, 'secret message', 'secret details', 'secret code');

/// The real one would send requests and start timers.
class RecordingPurchaseReporter extends PurchaseReporter {
  RecordingPurchaseReporter(this._progress);

  final PurchaseReportProgress _progress;
  final reported = <CustomerSubscription>[];
  int reportNowCount = 0;

  @override
  PurchaseReportProgress build() => _progress;

  @override
  void reportNow() => reportNowCount++;

  @override
  void reportCompleted(CustomerSubscription customer) => reported.add(customer);
}

/// The signed-in app with the credits page open and a purchases page on it.
class SubscriptionPageApp {
  SubscriptionPageApp(
    this.tester, {
    PurchaseReportProgress progress = PurchaseReportProgress.none,
  }) : reporter = RecordingPurchaseReporter(progress);

  final WidgetTester tester;
  final RecordingPurchaseReporter reporter;
  late final ProviderContainer container;

  FakePurchasesGateway get gateway =>
      container.read(purchasesGatewayProvider) as FakePurchasesGateway;

  Future<void> open(
    PageRouteInfo<Object?> route, {
    bool isSdkUsable = true,
  }) async {
    await openCredits(isSdkUsable: isSdkUsable);
    unawaited(container.read(appRouterProvider).push(route));
    await tester.pumpAndSettle();
  }

  /// Leaves only the calls to the [gateway] that opening the page causes.
  Future<void> openCredits({
    CustomerSubscription? subscription,
    bool isSdkUsable = true,
    Answer respondFromApi = respondAsApi,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    container = await pumpApp(
      tester,
      signedInAccount: const Account(id: accountId),
      overrides: [purchaseReporterProvider.overrideWith(() => reporter)],
      respondFromApi: respondFromApi,
    );
    if (subscription != null) {
      gateway.subscription = subscription;
    }
    if (!isSdkUsable) {
      gateway.failure = const PurchasesFailure('networkError');
    }
    container.listen(purchasesAccountProvider, (_, _) {});
    await tester.pumpAndSettle();
    expect(container.read(purchasesAccountProvider).isSdkUsable, isSdkUsable);
    gateway.calls.clear();
    unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
    await tester.pumpAndSettle();
  }

  String log() => [
    for (final entry in container.read(talkerProvider).history)
      '${entry.generateTextMessage()} ${entry.exception} ${entry.error}',
  ].join('\n');
}
