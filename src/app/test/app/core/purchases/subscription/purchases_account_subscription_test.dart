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
      latest: cached.latest!.copyWith(isCancelled: true),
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
}
