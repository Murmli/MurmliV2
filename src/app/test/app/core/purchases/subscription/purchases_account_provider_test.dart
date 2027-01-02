import 'dart:async';

import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';

import 'purchases_account_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PurchasesAccountSetup setup;

  setUp(() async {
    setup = PurchasesAccountSetup();
    await LocaleSettings.setLocale(AppLocale.de);
    addTearDown(() => LocaleSettings.setLocale(AppLocale.de));
  });

  test('the SDK is configured once and only with the confirmed id', () async {
    final pending = Completer<ResponseBody>();
    setup.answer = (_) => pending.future;
    await setup.startRestored();
    expect(setup.gateway.calls, isEmpty);
    expect(setup.state(), loadingAccount);

    pending.complete(jsonResponse({'id': accountId}));
    await pumpEventQueue();
    await setup.returnToForeground();

    expect(setup.gateway.calls, ['configure $accountId de', 'read', 'read']);
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('an id that cannot be confirmed leaves the subscription unavailable '
      'until the next occasion', () async {
    setup.answer = (_) async => ResponseBody.fromString('', 503);
    await setup.startRestored();
    expect(setup.gateway.calls, isEmpty);
    expect(setup.state(), unavailableAccount);

    setup.answer = respondAsApi;
    await setup.returnToNetwork();
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a process whose SDK is already configured logs in instead', () async {
    setup.gateway.customerId = 'before-hot-restart';
    await setup.start();
    await setup.signInAs('a');

    expect(setup.gateway.calls, ['language de', 'logIn a']);
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a second account logs in without a reset and without anything left of '
      'the first', () async {
    setup.gateway.subscription = subscribed(requestedAt: setup.now);
    await setup.start();
    await setup.signInAs('a');
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));

    await setup.session().signOut();
    expect(setup.state(), unavailableAccount);

    setup.gateway
      ..calls.clear()
      ..pendingLogIn = Completer()
      ..subscription = CustomerSubscription(
        requestedAt: setup.now.subtract(const Duration(days: 1)),
      );
    await setup.signInAs('b');
    expect(setup.state(), loadingAccount);

    setup.gateway.pendingLogIn!.complete();
    await pumpEventQueue();
    expect(setup.gateway.calls, ['language de', 'logIn b']);
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a report about the first account never shows for the '
      'second', () async {
    await setup.start();
    await setup.signInAs('a');
    final reported = subscribed(requestedAt: setup.now);
    setup.gateway.report(reported);
    expect(setup.state(), setup.usableWith(reported));
    await setup.session().signOut();

    setup.gateway
      ..pendingLogIn = Completer()
      ..subscription = CustomerSubscription(
        requestedAt: setup.now.subtract(const Duration(days: 1)),
      );
    await setup.signInAs('b');
    expect(setup.state(), loadingAccount);

    setup.gateway.pendingLogIn!.complete();
    await pumpEventQueue();
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a language that the SDK rejects does not keep the second account from '
      'logging in', () async {
    await setup.start();
    await setup.signInAs('a');
    await setup.session().signOut();

    setup.gateway
      ..calls.clear()
      ..languageFailure = networkFailure;
    await setup.signInAs('b');

    expect(setup.gateway.calls, ['language de', 'logIn b']);
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a failed log-in leaves the SDK unusable until an occasion repeats '
      'it', () async {
    await setup.start();
    await setup.signInAs('a');
    await setup.session().signOut();
    setup.gateway.failure = networkFailure;
    await setup.signInAs('b');
    expect(setup.state(), unavailableAccount);

    setup.gateway
      ..failure = null
      ..calls.clear();
    await setup.returnToForeground();
    expect(setup.gateway.calls, contains('logIn b'));
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('a log-in that ends after a further change of the account does not '
      'count', () async {
    await setup.start();
    await setup.signInAs('a');
    await setup.session().signOut();
    final pending = setup.gateway.pendingLogIn = Completer();
    await setup.signInAs('b');
    await setup.session().signOut();
    await setup.signInAs('c');
    expect(setup.gateway.calls, isNot(contains('logIn c')));

    setup.gateway.pendingLogIn = Completer();
    pending.complete();
    await pumpEventQueue();
    expect(setup.gateway.calls.last, 'logIn c');
    expect(setup.state(), loadingAccount);

    setup.gateway.pendingLogIn!.complete();
    await pumpEventQueue();
    expect(setup.gateway.customerId, 'c');
    expect(setup.state(), setup.usableWith(setup.gateway.subscription));
  });

  test('signing out calls nothing', () async {
    await setup.start();
    await setup.signInAs('a');
    setup.gateway.calls.clear();

    await setup.session().signOut();
    await pumpEventQueue();
    await setup.returnToForeground();
    await setup.refresh();

    expect(setup.gateway.calls, isEmpty);
    expect(setup.state(), unavailableAccount);
  });

  final possibleDeletions = {
    'a deletion': () => setup.session().deleteAccount(),
    'a session that auth rejects': () async {
      setup.isSessionRejected = true;
      await setup.session().accessToken(
        rejected: jsonWebTokenIssuedAt(setup.now),
      );
    },
    'an account that the API reports as gone': () =>
        setup.session().signOutOfGoneAccount(),
  };
  for (final MapEntry(key: description, value: end)
      in possibleDeletions.entries) {
    test('$description resets the SDK once', () async {
      await setup.start();
      await setup.signInAs('a');
      setup.gateway.calls.clear();

      await end();
      await pumpEventQueue();
      await setup.returnToForeground();

      expect(setup.gateway.calls, ['logOut']);
      expect(setup.state(), unavailableAccount);
    });
  }

  test('a possible deletion neither configures the SDK nor resets an '
      'anonymous one', () async {
    setup.answer = (_) async => ResponseBody.fromString('', 503);
    await setup.startRestored();
    await setup.session().signOutOfGoneAccount();
    await pumpEventQueue();
    expect(setup.gateway.calls, isEmpty);

    await setup.signInAs('a');
    setup.gateway
      ..anonymous = true
      ..calls.clear();
    await setup.session().signOutOfGoneAccount();
    await pumpEventQueue();
    expect(setup.gateway.calls, isEmpty);
  });

  test('occasions during an attempt share it', () async {
    setup.gateway.customerId = 'before-hot-restart';
    await setup.start();
    setup.gateway.pendingLogIn = Completer();
    await setup.signInAs('a');
    await setup.returnToForeground();
    await setup.returnToNetwork();
    setup.gateway.pendingLogIn!.complete();
    await pumpEventQueue();

    expect(setup.gateway.calls, ['language de', 'logIn a']);
  });

  test('refreshes during an attempt share one fresh read after it', () async {
    setup.gateway.customerId = 'before-hot-restart';
    await setup.start();
    setup.gateway.pendingLogIn = Completer();
    await setup.signInAs('a');
    final refreshes = [setup.refresh(), setup.refresh()];
    await setup.returnToForeground();
    setup.gateway.pendingLogIn!.complete();
    await Future.wait(refreshes);
    await pumpEventQueue();

    expect(setup.gateway.calls, ['language de', 'logIn a', 'read fresh']);
  });

  test('a refresh that waited through a change of the account reads '
      'nothing', () async {
    setup.gateway.customerId = 'before-hot-restart';
    await setup.start();
    final pending = setup.gateway.pendingLogIn = Completer();
    await setup.signInAs('a');
    final refresh = setup.refresh();
    await setup.session().signOut();
    pending.complete();
    await refresh;

    expect(setup.gateway.calls, ['language de', 'logIn a']);
    expect(setup.state(), unavailableAccount);
  });

  test('the language of the SDK follows the app once it is '
      'configured', () async {
    await setup.start();
    await LocaleSettings.setLocale(AppLocale.en);
    await pumpEventQueue();
    expect(setup.gateway.calls, isEmpty);

    await setup.signInAs('a');
    await LocaleSettings.setLocale(AppLocale.de);
    await pumpEventQueue();

    expect(setup.gateway.calls, ['configure a en', 'read', 'language de']);
  });

  test(
    'an error of the SDK leaves only its step and code in the log',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('purchases_flutter'),
            (call) async => call.method == 'isConfigured'
                ? true
                : throw PlatformException(
                    code: '10',
                    message: 'secret message for a',
                    details: 'secret details',
                  ),
          );
      await setup.start(purchasesGateway: const PurchasesGateway());
      setup.container.read(talkerProvider).cleanHistory();
      await setup.signInAs('account-a');

      expect(setup.state(), unavailableAccount);
      expect(setup.log(), contains('networkError'));
      expect(setup.log(), isNot(contains('secret')));
      expect(setup.log(), isNot(contains('account-a')));
    },
  );
}
