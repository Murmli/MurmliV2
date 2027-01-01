import 'dart:async';

import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_report_random_provider.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/credits/providers/credits_refresh_after_purchase_provider.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../../helpers/authentication.dart';
import '../../../../helpers/fakes/purchases_gateway.dart';
import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';
import '../../../features/credits/credits_test_setup.dart';
import '../../sync/live/sync_scheduler_test_setup.dart' show settle;
import '../../sync/sync_test_setup.dart';

const _purchasesPath = '/v1/users/me/purchases';
const _latency = Duration(milliseconds: 10);

/// Longer than all six attempts with their waits.
const allAttempts = Duration(seconds: 40);

void purchaseReportTest(
  String description,
  void Function(PurchaseReportTestApp app) body,
) => test(description, () {
  TestWidgetsFlutterBinding.ensureInitialized();
  fakeAsync((async) => body(PurchaseReportTestApp(async)));
});

Future<ResponseBody> accept(RequestOptions request) async =>
    jsonResponse({'subscriptionChanged': true});

Future<ResponseBody> leaveUnanswered(RequestOptions request) =>
    Completer<ResponseBody>().future;

Answer problem(int status, String code, {int? retryAfterSeconds}) =>
    (_) async => jsonResponse(
      {'type': 'tag:murmli.de,2026:$code', 'status': status},
      statusCode: status,
      headers: {
        if (retryAfterSeconds != null) 'retry-after': ['$retryAfterSeconds'],
      },
    );

/// The app on one device with a scripted backend, whose sync answers with
/// [status]. Its requests take [_latency].
class PurchaseReportTestApp {
  PurchaseReportTestApp(this.async) {
    addTearDown(database.close);
  }

  final FakeAsync async;
  final database = AppDatabase(NativeDatabase.memory());
  late final clock = async.getClock(DateTime.utc(2026, 12, 10, 12));
  final requests = <String>[];
  AccountStatus status = creditsStatus;
  Answer answerPurchase = accept;

  /// Answers with [status] while `null`.
  Answer? answerSync;
  bool hasNetwork = true;
  String signedInId = accountId;
  late FakePurchasesGateway gateway;
  late ProviderContainer container;

  List<String> get reports => [
    for (final request in requests)
      if (request.startsWith('POST $_purchasesPath')) request,
  ];
  int get creditRequestCount =>
      requests.where((request) => request.startsWith('GET /v1/credits')).length;
  PurchaseReportProgress get progress =>
      container.read(purchaseReporterProvider);
  PurchaseReporter get reporter =>
      container.read(purchaseReporterProvider.notifier);

  /// Starts the app with a restored session. A second call after [stop] is a
  /// restart on the same device.
  void start({bool isSignedIn = true, CustomerSubscription? customer}) {
    gateway = FakePurchasesGateway();
    if (customer != null) {
      gateway.subscription = customer;
    }
    container = createContainer(
      settle(async, createPreferences({PreferenceKeys.installed: true})),
      database: database,
      clock: clock,
      purchasesGateway: gateway,
      secureStorage: isSignedIn ? storedSession(signedInId) : null,
      overrides: [
        appForegroundProvider.overrideWithBuild((ref, notifier) => true),
        purchaseReportRandomProvider.overrideWithValue(FixedRandom(0.5)),
      ],
    );
    recordAuthenticationRequests(
      container,
      respondFromAuth: (request) async => request.uri.path == tokenPath
          ? jsonResponse({'token': jsonWebTokenIssuedAt(clock.now())})
          : await respondAsAuth(request),
      respondFromApi: _respond,
    );
    settle(async, container.read(signedInAccountProvider.notifier).restore());
    container
      ..read(syncSchedulerProvider)
      ..listen(purchaseReporterProvider, (_, _) {})
      ..listen(creditsRefreshAfterPurchaseProvider, (_, _) {});
    elapse(const Duration(milliseconds: 300));
  }

  void stop() {
    container.dispose();
    elapse(Duration.zero);
    requests.clear();
  }

  void elapse(Duration duration) => async.elapse(duration);

  CustomerSubscription subscribed({Duration age = Duration.zero}) {
    final requestedAt = clock.now().subtract(age);
    return CustomerSubscription(
      requestedAt: requestedAt,
      subscriptions: [
        StoreSubscription(
          store: SubscriptionStore.appStore,
          endsAt: DateTime.utc(2031, 4, 5),
        ),
      ],
    );
  }

  CustomerSubscription unsubscribed({Duration age = Duration.zero}) =>
      CustomerSubscription(requestedAt: clock.now().subtract(age));

  void purchase() => complete(subscribed());

  void complete(CustomerSubscription customer) => reporter.reportCompleted(
    customer,
    account: container.read(signedInAccountProvider),
  );

  void synchronize() {
    unawaited(container.read(syncSchedulerProvider).syncNow());
    elapse(const Duration(milliseconds: 100));
  }

  void returnToForeground() {
    container.read(appForegroundProvider.notifier).state = false;
    async.flushMicrotasks();
    container.read(appForegroundProvider.notifier).state = true;
    elapse(const Duration(milliseconds: 100));
  }

  void setNetwork({required bool isAvailable}) {
    hasNetwork = isAvailable;
    container.read(networkAvailableProvider.notifier).state = isAvailable;
    elapse(const Duration(milliseconds: 100));
  }

  void signInAs(String id) {
    signedInId = id;
    final signIn = container
        .read(signedInAccountProvider.notifier)
        .signInWithEmail(email: signInEmail, password: signInPassword);
    elapse(const Duration(milliseconds: 50));
    settle(async, signIn);
  }

  void signOut() =>
      settle(async, container.read(signedInAccountProvider.notifier).signOut());

  List<PurchaseReportRow> storedReports() =>
      settle(async, database.select(database.purchaseReports).get());

  String log() => logOf(container);

  Future<ResponseBody> _respond(RequestOptions request) async {
    requests.add('${request.method} ${request.uri.path} $signedInId');
    if (!hasNetwork) {
      return withoutNetwork(request);
    }
    await Future<void>.delayed(_latency);
    return switch ((request.method, request.uri.path)) {
      ('POST', _purchasesPath) => await answerPurchase(request),
      ('POST', '/v1/sync') =>
        await answerSync?.call(request) ?? jsonResponse(_syncResponse()),
      ('GET', '/v1/credits') => jsonResponse(creditsBody(balance: 12)),
      ('GET', '/v1/users/me') => jsonResponse({'id': signedInId}),
      ('DELETE', '/v1/users/me') => ResponseBody.fromString('', 204),
      _ => ResponseBody.fromString('', 404),
    };
  }

  Map<String, Object?> _syncResponse() => {
    'results': const <Object?>[],
    'scopes': [
      scopeBlock(
        personalScopeId,
        fullState: true,
        records: [accountStatusRecord(status)],
      ),
    ],
    'removedScopes': const <Object?>[],
    'coversAllScopes': true,
    'token': firstToken,
    'hasMore': false,
    'serverTime': clock.now().millisecondsSinceEpoch,
    'settings': const {
      'pollIntervalSeconds': 60,
      'maxCommandsPerRequest': 500,
      'maxRequestBytes': 1000000,
    },
  };
}
