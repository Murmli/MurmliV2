import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_translation.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

const _requestDate = '2026-12-10T12:00:00Z';
const _pastDate = '2026-12-09T12:00:00Z';
const _futureDate = '2026-12-20T12:00:00Z';
const _laterDate = '2026-12-25T12:00:00Z';

SubscriptionInfo _subscription({
  String? expiresDate,
  String? gracePeriodExpiresDate,
  String? unsubscribeDetectedAt,
  String? billingIssuesDetectedAt,
  String? autoResumeDate,
  Store store = Store.appStore,
  bool willRenew = true,
}) => SubscriptionInfo(
  'product',
  _pastDate,
  true,
  true,
  willRenew,
  expiresDate: expiresDate,
  gracePeriodExpiresDate: gracePeriodExpiresDate,
  unsubscribeDetectedAt: unsubscribeDetectedAt,
  billingIssuesDetectedAt: billingIssuesDetectedAt,
  autoResumeDate: autoResumeDate,
  store: store,
);

CustomerInfo _customerInfo(
  List<SubscriptionInfo> subscriptions, {
  String requestDate = _requestDate,
  VerificationResult verification = VerificationResult.notRequested,
}) => CustomerInfo(
  EntitlementInfos(const {}, const {}, verification: verification),
  const {},
  const [],
  const [],
  const [],
  _pastDate,
  'account',
  const {},
  requestDate,
  subscriptionsByProductIdentifier: {
    for (final (index, subscription) in subscriptions.indexed)
      'product-$index': subscription,
  },
);

void main() {
  final requestedAt = DateTime.parse(_requestDate);

  SubscriptionStatus? statusOf(
    List<SubscriptionInfo> subscriptions, {
    DateTime? now,
  }) =>
      customerSubscriptionOf(_customerInfo(subscriptions))
          .statusAt(now ?? requestedAt);

  SubscriptionStatus running({
    required bool isCancelled,
    required String? endsOrRenews,
  }) => RunningSubscription(
    requestedAt: requestedAt,
    isCancelled: isCancelled,
    endsOrRenewsAt: endsOrRenews == null ? null : DateTime.parse(endsOrRenews),
  );

  group('customerSubscriptionOf', () {
    test('a subscription with a future end is running and renews then', () {
      expect(
        statusOf([_subscription(expiresDate: _futureDate)]),
        running(isCancelled: false, endsOrRenews: _futureDate),
      );
    });

    test('of several subscriptions the one that ends last counts', () {
      expect(
        statusOf([
          _subscription(expiresDate: _futureDate),
          _subscription(
            expiresDate: _laterDate,
            unsubscribeDetectedAt: _pastDate,
          ),
          _subscription(expiresDate: _pastDate),
        ]),
        running(isCancelled: true, endsOrRenews: _laterDate),
      );
    });

    test('a detected unsubscription is a cancellation, a missing renewal '
        'alone is none', () {
      expect(
        statusOf([
          _subscription(
            expiresDate: _futureDate,
            unsubscribeDetectedAt: _pastDate,
            billingIssuesDetectedAt: _pastDate,
          ),
        ]),
        running(isCancelled: true, endsOrRenews: _futureDate),
      );
      expect(
        statusOf([_subscription(expiresDate: _futureDate, willRenew: false)]),
        running(isCancelled: false, endsOrRenews: _futureDate),
      );
    });

    test('a billing issue without a cancellation is active without a renewal '
        'date', () {
      expect(
        statusOf([
          _subscription(
            expiresDate: _futureDate,
            billingIssuesDetectedAt: _pastDate,
            willRenew: false,
          ),
        ]),
        running(isCancelled: false, endsOrRenews: null),
      );
    });

    test('a subscription in its grace period is running', () {
      expect(
        statusOf([
          _subscription(
            expiresDate: _pastDate,
            gracePeriodExpiresDate: _futureDate,
            billingIssuesDetectedAt: _pastDate,
          ),
        ]),
        running(isCancelled: false, endsOrRenews: null),
      );
    });

    test('purchases without an end and subscriptions that had ended at the '
        'request are no subscription', () {
      expect(
        statusOf([_subscription(), _subscription(expiresDate: _pastDate)]),
        NoSubscription(requestedAt: requestedAt),
      );
      expect(statusOf([]), NoSubscription(requestedAt: requestedAt));
    });

    test('an end that passed after the request leaves the status open', () {
      expect(
        statusOf([
          _subscription(expiresDate: _futureDate),
        ], now: DateTime.parse(_laterDate)),
        isNull,
      );
    });

    test('an unreadable date fails without quoting it', () {
      expect(
        () => customerSubscriptionOf(
          _customerInfo([], requestDate: 'unreadable'),
        ),
        throwsA(
          isA<PurchasesFailure>().having(
            (failure) => '$failure',
            'text',
            isNot(contains('unreadable')),
          ),
        ),
      );
    });

    test('a cancelled subscription and a renewing one that ends earlier in '
        'the other store both arrive', () {
      final customer = customerSubscriptionOf(
        _customerInfo([
          _subscription(
            expiresDate: _laterDate,
            unsubscribeDetectedAt: _pastDate,
          ),
          _subscription(
            store: Store.playStore,
            expiresDate: _futureDate,
            billingIssuesDetectedAt: _pastDate,
          ),
          _subscription(),
        ]),
      );

      expect(customer.subscriptions, [
        StoreSubscription(
          store: SubscriptionStore.appStore,
          endsAt: DateTime.parse(_laterDate),
          isCancelled: true,
        ),
        StoreSubscription(
          store: SubscriptionStore.googlePlay,
          endsAt: DateTime.parse(_futureDate),
          billingIssueDetectedAt: DateTime.parse(_pastDate),
        ),
      ]);
    });

    for (final store in Store.values) {
      final expected = switch (store) {
        Store.appStore || Store.macAppStore => SubscriptionStore.appStore,
        Store.playStore => SubscriptionStore.googlePlay,
        _ => SubscriptionStore.other,
      };
      test('a subscription from ${store.name} counts as '
          '${expected.name}', () {
        final customer = customerSubscriptionOf(
          _customerInfo([
            _subscription(store: store, expiresDate: _futureDate),
          ]),
        );

        expect(customer.subscriptions.single.store, expected);
      });
    }

    test('the end of a pause arrives, an unreadable one fails without quoting '
        'it', () {
      CustomerSubscription pausedUntil(String date) => customerSubscriptionOf(
        _customerInfo([
          _subscription(expiresDate: _pastDate, autoResumeDate: date),
        ]),
      );

      expect(
        pausedUntil(_futureDate).subscriptions.single.resumesAt,
        DateTime.parse(_futureDate),
      );
      expect(
        () => pausedUntil('unreadable'),
        throwsA(
          isA<PurchasesFailure>().having(
            (failure) => '$failure',
            'text',
            isNot(contains('unreadable')),
          ),
        ),
      );
    });

    for (final verification in VerificationResult.values) {
      final isFromDeviceStore =
          verification == VerificationResult.verifiedOnDevice;
      test('data with the verification ${verification.name} comes from the '
          '${isFromDeviceStore ? 'store of the device' : 'server'}', () {
        expect(
          customerSubscriptionOf(_customerInfo([], verification: verification))
              .isFromDeviceStore,
          isFromDeviceStore,
        );
      });
    }

    test('the texts of the data and its subscriptions name neither store nor '
        'date', () {
      final customer = customerSubscriptionOf(
        _customerInfo([_subscription(expiresDate: _futureDate)]),
      );

      for (final text in ['$customer', '${customer.subscriptions.single}']) {
        expect(text, isNot(contains('2026')));
        expect(text, isNot(contains('appStore')));
      }
    });
  });
}
