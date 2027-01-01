import 'dart:async';

import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_state.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchases_account_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PurchasesAccountSetup setup;

  setUp(() async {
    setup = PurchasesAccountSetup();
    await LocaleSettings.setLocale(AppLocale.de);
    addTearDown(() => LocaleSettings.setLocale(AppLocale.de));
  });

  test('a report of the SDK counts neither during a change nor when it is '
      'older', () async {
    await setup.start();
    await setup.signInAs('a');
    await setup.session().signOut();
    setup.gateway
      ..pendingLogIn = Completer()
      ..subscription = CustomerSubscription(requestedAt: setup.now);
    await setup.signInAs('b');

    setup.gateway.report(
      subscribed(requestedAt: setup.now.add(const Duration(seconds: 1))),
    );
    expect(setup.state(), loadingAccount);

    setup.gateway.pendingLogIn!.complete();
    await pumpEventQueue();
    setup.gateway.report(
      subscribed(requestedAt: setup.now.subtract(const Duration(seconds: 1))),
    );
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));

    final newer = subscribed(
      requestedAt: setup.now.add(const Duration(seconds: 1)),
    );
    setup.gateway.report(newer);
    expect(setup.state(), setup.usableWith(newer));
  });

  test('data from before an end that has passed since is replaced by a fresh '
      'read', () async {
    await setup.start();
    setup.gateway.subscription = subscribed(requestedAt: setup.now);
    await setup.signInAs('a');

    setup.now = setup.now.add(const Duration(days: 11));
    final renewed = setup.gateway.freshSubscription = subscribed(
      requestedAt: setup.now,
    );
    setup.gateway.calls.clear();
    final states = <PurchasesAccountState>[];
    setup.container.listen(
      purchasesAccountProvider,
      (_, next) => states.add(next),
    );
    await setup.returnToForeground();

    expect(setup.gateway.calls, ['read', 'read fresh']);
    expect(states, [
      const PurchasesAccountState(
        isSdkUsable: true,
        subscription: SubscriptionLoading(),
      ),
      setup.usableWith(renewed),
    ]);
  });

  test(
    'without a fresh setup.answer an end that has passed is unavailable, not a '
    'missing subscription',
    () async {
      await setup.start();
      setup.gateway.subscription = subscribed(requestedAt: setup.now);
      await setup.signInAs('a');

      setup.now = setup.now.add(const Duration(days: 11));
      setup.gateway.failure = networkFailure;
      await setup.refresh();

      expect(
        setup.state(),
        const PurchasesAccountState(
          isSdkUsable: true,
          subscription: SubscriptionUnavailable(),
        ),
      );
    },
  );

  test('a failed read keeps the data that still holds', () async {
    await setup.start();
    setup.gateway.subscription = subscribed(requestedAt: setup.now);
    await setup.signInAs('a');
    setup.gateway.failure = networkFailure;

    await setup.refresh();

    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a refresh shows a cancellation that the cache of the SDK does not know '
      'yet, a return to the app reads the cache', () async {
    await setup.start();
    final cached = setup.gateway.subscription = subscribed(
      requestedAt: setup.now,
    );
    await setup.signInAs('a');
    final cancelled = setup.gateway.freshSubscription = CustomerSubscription(
      requestedAt: setup.now.add(const Duration(seconds: 1)),
      subscriptions: [cached.subscriptions.single.copyWith(isCancelled: true)],
    );

    await setup.returnToForeground();
    expect(setup.state(), setup.usableWith(cached));
    await setup.refresh();
    expect(setup.state(), setup.usableWith(cancelled));
  });

  test('the text of a state names no dates', () async {
    await setup.start();
    setup.gateway.subscription = subscribed(requestedAt: setup.now);
    await setup.signInAs('a');

    expect('${setup.state()}', isNot(contains('2026')));
  });

  group('refresh', () {
    const second = Duration(seconds: 1);
    late CustomerSubscription signInData;

    Future<void> startSignedIn() async {
      await setup.start();
      signInData = setup.gateway.subscription = subscribed(
        requestedAt: setup.now,
      );
      await setup.signInAs('a');
    }

    test('succeeds with new data from the server', () async {
      await startSignedIn();
      final fresh = setup.gateway.freshSubscription = subscribed(
        requestedAt: setup.now.add(second),
      );

      expect(await setup.refresh(), isTrue);
      expect(setup.lastFromServer(), fresh);
    });

    test('does not succeed when the read fails, and the last data from the '
        'server stays', () async {
      await startSignedIn();
      setup.gateway.failure = networkFailure;

      expect(await setup.refresh(), isFalse);
      expect(setup.lastFromServer(), signInData);
    });

    test('does not succeed with data from the store of the device, which only '
        'the shown subscription follows', () async {
      await startSignedIn();
      final ofDevice = setup.gateway.freshSubscription = CustomerSubscription(
        requestedAt: setup.now.add(second),
        isFromDeviceStore: true,
      );

      expect(await setup.refresh(), isFalse);
      expect(setup.lastFromServer(), signInData);
      expect(setup.state(), setup.usableWith(ofDevice));
    });

    test('does not succeed with data older than the last from the '
        'server', () async {
      await startSignedIn();
      setup.gateway.freshSubscription = subscribed(
        requestedAt: setup.now.subtract(second),
      );

      expect(await setup.refresh(), isFalse);
      expect(setup.lastFromServer(), signInData);
    });

    test('does not succeed when only the log-in delivered data', () async {
      setup.gateway.customerId = 'before-hot-restart';
      final logIn = setup.gateway.pendingLogIn = Completer();
      final freshRead = setup.gateway.pendingFreshRead = Completer();
      await startSignedIn();
      final refresh = setup.refresh();
      logIn.complete();
      await pumpEventQueue();
      setup.gateway.failure = networkFailure;
      freshRead.complete();

      expect(await refresh, isFalse);
      expect(setup.lastFromServer(), signInData);
    });

    test('succeeds after data from the store of a device whose clock is '
        'ahead', () async {
      await startSignedIn();
      final ofDevice = setup.gateway.freshSubscription = CustomerSubscription(
        requestedAt: setup.now.add(const Duration(hours: 1)),
        isFromDeviceStore: true,
      );
      await setup.refresh();
      final fresh = setup.gateway.freshSubscription = subscribed(
        requestedAt: setup.now.add(second),
      );

      expect(await setup.refresh(), isTrue);
      expect(setup.lastFromServer(), fresh);
      expect(setup.state(), setup.usableWith(ofDevice));
    });

    for (final isSecondSuccessful in [true, false]) {
      test(
        'during an attempt that ${isSecondSuccessful ? 'fails' : 'succeeds'} '
        '${isSecondSuccessful ? 'succeeds' : 'does not succeed'} with its '
        'own read',
        () async {
          await startSignedIn();
          final firstRead = setup.gateway.pendingFreshRead = Completer();
          final first = setup.refresh();
          await pumpEventQueue();
          final waiting = setup.refresh();
          if (isSecondSuccessful) {
            setup.gateway.failure = networkFailure;
          }
          final secondRead = setup.gateway.pendingFreshRead = Completer();
          firstRead.complete();
          expect(await first, !isSecondSuccessful);
          await pumpEventQueue();

          setup.gateway.failure = isSecondSuccessful ? null : networkFailure;
          secondRead.complete();

          expect(await waiting, isSecondSuccessful);
        },
      );
    }

    test('during an attempt is shared by every caller', () async {
      await startSignedIn();
      setup.gateway.pendingFreshRead = Completer();
      final running = setup.refresh();
      final waiting = [setup.refresh(), setup.refresh()];
      setup.gateway.pendingFreshRead!.complete();

      expect(await running, isTrue);
      expect(await Future.wait(waiting), [true, true]);
      expect(
        setup.gateway.calls.where((call) => call == 'read fresh'),
        hasLength(2),
      );
    });

    test('succeeds with its own read after an attempt that ended with an '
        'unexpected error', () async {
      await startSignedIn();
      final firstRead = setup.gateway.pendingFreshRead = Completer();
      final first = expectLater(setup.refresh(), throwsUnsupportedError);
      final waiting = setup.refresh();
      setup.gateway.pendingFreshRead = null;
      firstRead.completeError(UnsupportedError('unexpected'));
      await first;

      expect(await waiting, isTrue);
    });

    test('that runs or waits through a change of the account does not succeed, '
        'and no data of the previous account is left', () async {
      await startSignedIn();
      final freshRead = setup.gateway.pendingFreshRead = Completer();
      final running = setup.refresh();
      final waiting = setup.refresh();
      await pumpEventQueue();

      await setup.session().signOut();
      expect(setup.state(), unavailableAccount);
      expect(setup.lastFromServer(), isNull);
      setup.gateway.pendingLogIn = Completer();
      await setup.signInAs('b');
      freshRead.complete();

      expect(await running, isFalse);
      expect(await waiting, isFalse);
      expect(setup.lastFromServer(), isNull);
    });

    test('does not succeed without a signed-in account', () async {
      await setup.start();

      expect(await setup.refresh(), isFalse);
    });
  });

  test('a report of the SDK from the server becomes the last data from the '
      'server, one from the store of the device does not', () async {
    await setup.start();
    await setup.signInAs('a');
    final reported = subscribed(requestedAt: setup.now);

    setup.gateway
      ..report(reported)
      ..report(
        CustomerSubscription(
          requestedAt: setup.now.add(const Duration(seconds: 1)),
          isFromDeviceStore: true,
        ),
      );

    expect(setup.lastFromServer(), reported);
  });
}
