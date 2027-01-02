import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('purchases_flutter');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const gateway = PurchasesGateway();
  late List<MethodCall> calls;
  PlatformException? failure;

  setUp(() {
    calls = [];
    failure = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          if (failure case final failure?) {
            throw failure;
          }
          return null;
        });
  });

  test('configuring silences the log of the SDK first, passes the account and '
      'the language and sends no device identifier', () async {
    await gateway.configure(
      apiKey: 'key',
      accountId: 'account',
      languageCode: 'de',
    );

    expect(
      [for (final call in calls) call.method],
      ['setLogHandler', 'setupPurchases'],
    );
    expect(
      calls.last.arguments,
      allOf(
        containsPair('apiKey', 'key'),
        containsPair('appUserId', 'account'),
        containsPair('preferredUILocaleOverride', 'de'),
        containsPair('deviceIdentifierCollectionMode', 'MANUAL_ONLY'),
      ),
    );
  });

  for (final (code, name) in [
    ('10', 'networkError'),
    ('7', 'receiptAlreadyInUseError'),
    ('not a number', 'unknownError'),
  ]) {
    test('a platform error with the code $code becomes $name without its '
        'message and details', () async {
      failure = PlatformException(
        code: code,
        message: 'secret message',
        details: {'account': 'secret details'},
      );

      await expectLater(
        gateway.logIn('account'),
        throwsA(
          isA<PurchasesFailure>()
              .having((failure) => failure.code, 'code', name)
              .having(
                (failure) => '$failure',
                'text',
                isNot(contains('secret')),
              ),
        ),
      );
    });
  }

  test('a fresh read drops the cache of the SDK before it asks', () async {
    failure = null;

    // The mock has no customer info to answer with.
    await expectLater(gateway.readFreshSubscription(), throwsA(anything));

    expect(
      [for (final call in calls) call.method],
      ['invalidateCustomerInfoCache', 'getCustomerInfo'],
    );
  });
}
