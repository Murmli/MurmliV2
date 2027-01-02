import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_continuation.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:flutter_test/flutter_test.dart';

const _appStoreRenews = RenewingContinuation({SubscriptionStore.appStore});
const _googlePlayRenews = RenewingContinuation({SubscriptionStore.googlePlay});

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);
  final tomorrow = now.add(const Duration(days: 1));
  final nextWeek = now.add(const Duration(days: 7));
  final yesterday = now.subtract(const Duration(days: 1));
  final aMinuteAgo = now.subtract(const Duration(minutes: 1));
  final sixtyDaysAgo = now.subtract(const Duration(days: 60));
  final ninetyDaysAgo = now.subtract(const Duration(days: 90));

  SubscriptionContinuation continuationOf(
    List<StoreSubscription> subscriptions, {
    bool isFreshlyRead = true,
  }) => subscriptionContinuationOf(
    CustomerSubscription(requestedAt: now, subscriptions: subscriptions),
    isFreshlyRead: isFreshlyRead,
    now: now,
  );

  StoreSubscription subscription({
    required DateTime endsAt,
    SubscriptionStore store = SubscriptionStore.appStore,
    bool isCancelled = false,
    DateTime? billingIssueDetectedAt,
    DateTime? resumesAt,
  }) => StoreSubscription(
    store: store,
    endsAt: endsAt,
    isCancelled: isCancelled,
    billingIssueDetectedAt: billingIssueDetectedAt,
    resumesAt: resumesAt,
  );

  group('subscriptionContinuationOf', () {
    test('a renewing subscription counts although a cancelled one in the other '
        'store ends later', () {
      expect(
        continuationOf([
          subscription(endsAt: nextWeek, isCancelled: true),
          subscription(store: SubscriptionStore.googlePlay, endsAt: tomorrow),
        ]),
        _googlePlayRenews,
      );
    });

    test('renewing subscriptions in both stores name both', () {
      expect(
        continuationOf([
          subscription(store: SubscriptionStore.googlePlay, endsAt: tomorrow),
          subscription(endsAt: nextWeek),
        ]),
        const RenewingContinuation({
          SubscriptionStore.appStore,
          SubscriptionStore.googlePlay,
        }),
      );
    });

    test('an uncancelled subscription renews until exactly 60 days after its '
        'end, and is none a moment later', () {
      expect(
        continuationOf([subscription(endsAt: aMinuteAgo)]),
        _appStoreRenews,
      );
      expect(
        continuationOf([subscription(endsAt: sixtyDaysAgo)]),
        _appStoreRenews,
      );
      expect(
        continuationOf([
          subscription(
            endsAt: sixtyDaysAgo.subtract(const Duration(microseconds: 1)),
          ),
        ]),
        const NoContinuation(),
      );
    });

    test('a pause that ended or a billing issue after the end starts the 60 '
        'days later', () {
      expect(
        continuationOf([
          subscription(endsAt: ninetyDaysAgo, resumesAt: aMinuteAgo),
        ]),
        _appStoreRenews,
      );
      expect(
        continuationOf([
          subscription(
            endsAt: ninetyDaysAgo,
            billingIssueDetectedAt: yesterday,
          ),
        ]),
        _appStoreRenews,
      );
    });

    for (final isCancelled in [false, true]) {
      test('a paused subscription renews when it is '
          '${isCancelled ? '' : 'not '}cancelled', () {
        expect(
          continuationOf([
            subscription(
              store: SubscriptionStore.googlePlay,
              endsAt: ninetyDaysAgo,
              isCancelled: isCancelled,
              resumesAt: tomorrow,
            ),
          ]),
          _googlePlayRenews,
        );
      });
    }

    test('a cancellation together with a billing issue is unknown within the '
        '60 days and none after them', () {
      StoreSubscription cancelledWithIssue(DateTime date) => subscription(
        endsAt: date,
        isCancelled: true,
        billingIssueDetectedAt: date,
      );

      expect(
        continuationOf([cancelledWithIssue(yesterday)]),
        const UnknownContinuation(),
      );
      expect(
        continuationOf([cancelledWithIssue(ninetyDaysAgo)]),
        const NoContinuation(),
      );
    });

    test('a renewing subscription from another store is unknown, but does not '
        'count next to one from Google Play', () {
      final ofOtherStore = subscription(
        store: SubscriptionStore.other,
        endsAt: nextWeek,
      );

      expect(continuationOf([ofOtherStore]), const UnknownContinuation());
      expect(
        continuationOf([
          ofOtherStore,
          subscription(store: SubscriptionStore.googlePlay, endsAt: tomorrow),
        ]),
        _googlePlayRenews,
      );
    });

    test('a cancelled subscription is ending while its end is ahead and none '
        'from its end on', () {
      expect(
        continuationOf([subscription(endsAt: tomorrow, isCancelled: true)]),
        const EndingContinuation(),
      );
      expect(
        continuationOf([subscription(endsAt: now, isCancelled: true)]),
        const NoContinuation(),
      );
    });

    test('a customer without subscriptions has none', () {
      expect(continuationOf([]), const NoContinuation());
    });

    test('without a fresh read only a renewing subscription from a known store '
        'still counts', () {
      expect(
        continuationOf([subscription(endsAt: tomorrow)], isFreshlyRead: false),
        _appStoreRenews,
      );
      for (final subscriptions in [
        <StoreSubscription>[],
        [subscription(endsAt: tomorrow, isCancelled: true)],
      ]) {
        expect(
          continuationOf(subscriptions, isFreshlyRead: false),
          const UnknownContinuation(),
        );
      }
      expect(
        subscriptionContinuationOf(null, isFreshlyRead: false, now: now),
        const UnknownContinuation(),
      );
    });
  });

  test('the text of a renewing continuation does not name the store', () {
    expect('$_appStoreRenews', isNot(contains('appStore')));
  });
}
