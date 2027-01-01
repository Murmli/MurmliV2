import 'dart:async';

import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/read_subscription_continuation.dart';
import 'package:app/app/core/purchases/subscription/subscription_continuation.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../../sync/live/sync_scheduler_test_setup.dart' show settle;
import 'purchases_account_test_setup.dart';

const _renewing = RenewingContinuation({SubscriptionStore.appStore});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PurchasesAccountSetup setup;

  setUp(() => setup = PurchasesAccountSetup());

  Future<void> startSignedIn({CustomerSubscription? subscription}) async {
    await setup.start();
    setup.gateway.subscription =
        subscription ?? subscribed(requestedAt: setup.now);
    await setup.signInAs('a');
  }

  Future<SubscriptionContinuation> read() =>
      readSubscriptionContinuation(setup.container);

  test('a cancellation that only the server knows counts', () async {
    await startSignedIn();
    final cached = setup.gateway.subscription;
    setup.gateway.freshSubscription = cached.copyWith(
      subscriptions: [cached.subscriptions.single.copyWith(isCancelled: true)],
    );

    expect(await read(), const EndingContinuation());
  });

  test('the time of the read decides whether a subscription still '
      'renews', () async {
    await startSignedIn();
    expect(await read(), _renewing);

    setup.now = setup.now.add(const Duration(days: 71));
    expect(await read(), const NoContinuation());
  });

  test('a failed read keeps a known renewing subscription and leaves '
      'everything else unknown', () async {
    await startSignedIn();
    setup.gateway.failure = networkFailure;
    expect(await read(), _renewing);

    setup.gateway.report(
      CustomerSubscription(
        requestedAt: setup.now.add(const Duration(seconds: 1)),
      ),
    );
    expect(await read(), const UnknownContinuation());
  });

  test('data from the store of the device without a subscription leaves it '
      'unknown', () async {
    await startSignedIn(
      subscription: CustomerSubscription(
        requestedAt: setup.now,
        isFromDeviceStore: true,
      ),
    );

    expect(await read(), const UnknownContinuation());
  });

  for (final (description, end) in <(String, void Function(Completer<void>))>[
    ('data', (pending) => pending.complete()),
    (
      'an unexpected error',
      (pending) => pending.completeError(UnsupportedError('unexpected')),
    ),
  ]) {
    test('after five seconds the last data decides, and $description '
        'afterwards throws nothing', () {
      fakeAsync((async) {
        final start = startSignedIn();
        async.elapse(const Duration(seconds: 1));
        settle(async, start);
        final pending = setup.gateway.pendingFreshRead = Completer();
        setup.gateway.freshSubscription = CustomerSubscription(
          requestedAt: setup.now,
        );
        SubscriptionContinuation? continuation;
        unawaited(read().then((result) => continuation = result));

        async.elapse(const Duration(milliseconds: 4999));
        expect(continuation, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(continuation, _renewing);

        end(pending);
        async.elapse(const Duration(seconds: 1));
        expect(continuation, _renewing);
      });
    });
  }

  test('after five seconds without a subscription in the last data it is '
      'unknown', () {
    fakeAsync((async) {
      final start = startSignedIn(
        subscription: CustomerSubscription(requestedAt: setup.now),
      );
      async.elapse(const Duration(seconds: 1));
      settle(async, start);
      setup.gateway.pendingFreshRead = Completer();
      SubscriptionContinuation? continuation;
      unawaited(read().then((result) => continuation = result));

      async.elapse(const Duration(seconds: 5));

      expect(continuation, const UnknownContinuation());
    });
  });

  test('a build without a key for the SDK leaves the subscription unknown and '
      'logs only the type of the error', () async {
    setup.answer = (_) async => ResponseBody.fromString('', 503);
    await setup.startRestored(flavor: Flavor.local, debugBuild: false);
    setup.answer = respondAsApi;

    expect(await read(), const UnknownContinuation());
    expect(setup.log(), contains('UnsupportedError'));
    expect(setup.log(), isNot(contains('Test Store')));
  });

  test('a session that ends during the read leaves nothing of its '
      'subscription', () async {
    await startSignedIn();
    final pending = setup.gateway.pendingFreshRead = Completer();
    final continuation = read();
    await pumpEventQueue();
    await setup.session().signOut();
    pending.complete();

    expect(await continuation, const UnknownContinuation());
  });
}
