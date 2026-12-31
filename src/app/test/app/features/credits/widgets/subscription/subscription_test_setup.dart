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
  final reported = <CustomerSubscription>[];

  @override
  PurchaseReportProgress build() => PurchaseReportProgress.none;

  @override
  void reportCompleted(CustomerSubscription customer) => reported.add(customer);
}

/// The signed-in app with the credits page open and a purchases page on it.
class SubscriptionPageApp {
  SubscriptionPageApp(this.tester);

  final WidgetTester tester;
  final reporter = RecordingPurchaseReporter();
  late final ProviderContainer container;

  FakePurchasesGateway get gateway =>
      container.read(purchasesGatewayProvider) as FakePurchasesGateway;

  Future<void> open(
    PageRouteInfo<Object?> route, {
    bool isSdkUsable = true,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    container = await pumpApp(
      tester,
      signedInAccount: const Account(id: accountId),
      overrides: [purchaseReporterProvider.overrideWith(() => reporter)],
    );
    if (!isSdkUsable) {
      gateway.failure = const PurchasesFailure('networkError');
    }
    container.listen(purchasesAccountProvider, (_, _) {});
    await tester.pumpAndSettle();
    expect(container.read(purchasesAccountProvider).isSdkUsable, isSdkUsable);
    unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
    await tester.pumpAndSettle();
    unawaited(container.read(appRouterProvider).push(route));
    await tester.pumpAndSettle();
  }

  String log() => [
    for (final entry in container.read(talkerProvider).history)
      '${entry.generateTextMessage()} ${entry.exception} ${entry.error}',
  ].join('\n');
}
