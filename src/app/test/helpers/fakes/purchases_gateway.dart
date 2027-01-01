import 'dart:async';

import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';

/// Behaves like the SDK of one process and records the calls that change it or
/// read from it.
class FakePurchasesGateway implements PurchasesGateway {
  final calls = <String>[];

  /// The customer the SDK runs under, `null` while it is not configured.
  String? customerId;
  bool anonymous = false;
  PurchasesFailure? failure;
  PurchasesFailure? languageFailure;

  /// Holds back the end of the next log-ins.
  Completer<void>? pendingLogIn;

  /// Holds back the end of the next fresh reads.
  Completer<void>? pendingFreshRead;

  /// What the cache of the SDK holds.
  CustomerSubscription subscription = CustomerSubscription(
    requestedAt: DateTime.utc(2026),
  );

  /// What the server would answer, [subscription] while `null`.
  CustomerSubscription? freshSubscription;
  CustomerSubscription? _lastReported;
  final _listeners = <void Function(CustomerSubscription)>[];

  void report(CustomerSubscription subscription) {
    _lastReported = subscription;
    for (final listener in _listeners.toList()) {
      listener(subscription);
    }
  }

  @override
  Future<bool> isConfigured() async => customerId != null;

  @override
  Future<void> configure({
    required String apiKey,
    required String accountId,
    required String languageCode,
  }) async {
    _record('configure $accountId $languageCode');
    customerId = accountId;
  }

  @override
  Future<CustomerSubscription> logIn(String accountId) async {
    calls.add('logIn $accountId');
    await pendingLogIn?.future;
    _throwFailure();
    customerId = accountId;
    anonymous = false;
    return subscription;
  }

  @override
  Future<void> logOut() async {
    _record('logOut');
    anonymous = true;
  }

  @override
  Future<bool> isAnonymous() async => anonymous;

  @override
  Future<CustomerSubscription> readSubscription() async {
    _record('read');
    return subscription;
  }

  @override
  Future<CustomerSubscription> readFreshSubscription() async {
    calls.add('read fresh');
    await pendingFreshRead?.future;
    _throwFailure();
    return freshSubscription ?? subscription;
  }

  @override
  Future<void> setLanguage(String languageCode) async {
    _record('language $languageCode');
    if (languageFailure case final failure?) {
      throw failure;
    }
  }

  @override
  void Function() listen(void Function(CustomerSubscription) onChange) {
    _listeners.add(onChange);
    if (_lastReported case final subscription?) {
      onChange(subscription);
    }
    return () => _listeners.remove(onChange);
  }

  void _record(String call) {
    calls.add(call);
    _throwFailure();
  }

  void _throwFailure() {
    if (failure case final failure?) {
      throw failure;
    }
  }
}
