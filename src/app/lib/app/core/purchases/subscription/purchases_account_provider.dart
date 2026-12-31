import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../authentication/account.dart';
import '../../authentication/confirmed_account_id_provider.dart';
import '../../authentication/signed_in_account_provider.dart';
import '../../build_mode/debug_build_provider.dart';
import '../../concurrency/serial_queue.dart';
import '../../flavor/flavor_provider.dart';
import '../../lifecycle/app_foreground_provider.dart';
import '../../localization/effective_language_code_provider.dart';
import '../../logging/talker_provider.dart';
import '../../network/network_available_provider.dart';
import '../../time/clock_provider.dart';
import '../sdk/purchases_api_key.dart';
import '../sdk/purchases_failure.dart';
import '../sdk/purchases_gateway_provider.dart';
import 'customer_subscription.dart';
import 'purchases_account_state.dart';
import 'subscription_status.dart';

part 'purchases_account_provider.g.dart';

/// Keeps the purchases SDK under the signed-in account and knows its
/// subscription. Reacts to occasions only while something listens to it.
@Riverpod(keepAlive: true)
class PurchasesAccount extends _$PurchasesAccount {
  final _sdkChanges = SerialQueue();
  Account? _account;
  var _isSdkUsable = false;
  CustomerSubscription? _known;
  Future<void>? _runningAttempt;

  @override
  PurchasesAccountState build() {
    final account = ref.watch(signedInAccountProvider);
    _account = account;
    _isSdkUsable = false;
    _known = null;
    ref
      ..onDispose(ref.watch(purchasesGatewayProvider).listen(_onReport))
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          unawaited(refresh());
        }
      })
      ..listen(networkAvailableProvider, (previous, isAvailable) {
        if (previous == false && isAvailable) {
          unawaited(refresh());
        }
      })
      ..listen(
        effectiveLanguageCodeProvider,
        (_, _) => unawaited(_sdkChanges.add(_updateLanguage)),
      );
    if (account == null &&
        ref.read(signedInAccountProvider.notifier).lastEndReason ==
            SessionEndReason.accountMayBeDeleted) {
      unawaited(_sdkChanges.add(_reset));
    }
    _runningAttempt = account == null ? null : _attempt(account);
    return _currentState();
  }

  /// Completes when the running attempt, or the one this call starts, has
  /// ended with any result, and at once when nobody is signed in.
  Future<void> refresh() {
    final account = _account;
    if (account == null || !_isSignedIn(account)) {
      return Future.value();
    }
    final runningAttempt = _runningAttempt;
    if (runningAttempt != null) {
      return runningAttempt;
    }
    final attempt = _runningAttempt = _attempt(account);
    state = _currentState();
    return attempt;
  }

  Future<void> _attempt(Account account) async {
    try {
      final subscriptionOfLogIn = _isSdkUsable
          ? null
          : await _identify(account);
      if (!_isSignedIn(account) || !_isSdkUsable) {
        return;
      }
      final gateway = ref.read(purchasesGatewayProvider);
      _accept(
        account,
        subscriptionOfLogIn ?? await _logged('read', gateway.readSubscription),
      );
      if (_isSignedIn(account) && _knownStatus() == null) {
        _accept(
          account,
          await _logged('fresh read', gateway.readFreshSubscription),
        );
      }
    } on PurchasesFailure {
      // Already logged, the state shows it and the next occasion tries again.
    } finally {
      if (_isSignedIn(account)) {
        _runningAttempt = null;
        state = _currentState();
      }
    }
  }

  /// The subscription is `null` when the SDK did not deliver one with the
  /// change.
  Future<CustomerSubscription?> _identify(Account account) async {
    await ref.read(confirmedAccountIdProvider.notifier).retry();
    if (!_isSignedIn(account)) {
      return null;
    }
    final accountId = ref.read(confirmedAccountIdProvider);
    return accountId == null
        ? null
        : _sdkChanges.add(() => _changeCustomer(account, accountId));
  }

  Future<CustomerSubscription?> _changeCustomer(
    Account account,
    String accountId,
  ) async {
    if (!_isSignedIn(account)) {
      return null;
    }
    final gateway = ref.read(purchasesGatewayProvider);
    final isConfigured = await _logged('configuration', gateway.isConfigured);
    if (isConfigured) {
      // After a hot restart the SDK still has the language from before.
      await _updateLanguage();
    }
    if (!_isSignedIn(account)) {
      return null;
    }
    CustomerSubscription? subscription;
    if (isConfigured) {
      subscription = await _logged('log-in', () => gateway.logIn(accountId));
    } else {
      await _logged(
        'configuration',
        () => gateway.configure(
          apiKey: purchasesApiKeyOf(
            ref.read(flavorProvider),
            defaultTargetPlatform,
            isDebugBuild: ref.read(debugBuildProvider),
          ),
          accountId: accountId,
          languageCode: ref.read(effectiveLanguageCodeProvider),
        ),
      );
    }
    if (!_isSignedIn(account)) {
      return null;
    }
    _isSdkUsable = true;
    return subscription;
  }

  Future<void> _reset() async {
    if (!_isSignedIn(null)) {
      return;
    }
    final gateway = ref.read(purchasesGatewayProvider);
    try {
      await _logged('log-out', () async {
        if (await gateway.isConfigured() &&
            !await gateway.isAnonymous() &&
            _isSignedIn(null)) {
          await gateway.logOut();
        }
      });
    } on PurchasesFailure {
      // Already logged. The next log-in replaces the customer anyway.
    }
  }

  Future<void> _updateLanguage() async {
    if (!ref.mounted) {
      return;
    }
    final gateway = ref.read(purchasesGatewayProvider);
    final languageCode = ref.read(effectiveLanguageCodeProvider);
    try {
      await _logged('language', () async {
        if (await gateway.isConfigured()) {
          await gateway.setLanguage(languageCode);
        }
      });
    } on PurchasesFailure {
      // Already logged. A wrong language must not keep anyone from buying.
    }
  }

  void _onReport(CustomerSubscription subscription) {
    // Until the change to the account has succeeded, reports can belong to the
    // previous customer.
    if (_isSdkUsable) {
      _accept(_account, subscription);
    }
  }

  void _accept(Account? account, CustomerSubscription subscription) {
    final known = _known;
    if (!_isSignedIn(account) ||
        (known != null &&
            subscription.requestedAt.isBefore(known.requestedAt))) {
      return;
    }
    _known = subscription;
    state = _currentState();
  }

  bool _isSignedIn(Account? account) =>
      ref.mounted && identical(ref.read(signedInAccountProvider), account);

  SubscriptionStatus? _knownStatus() =>
      _known?.statusAt(ref.read(appClockProvider).now());

  PurchasesAccountState _currentState() => PurchasesAccountState(
    isSdkUsable: _isSdkUsable,
    subscription:
        _knownStatus() ??
        (_runningAttempt == null
            ? const SubscriptionUnavailable()
            : const SubscriptionLoading()),
  );

  Future<T> _logged<T>(String step, Future<T> Function() call) async {
    final talker = ref.read(talkerProvider);
    try {
      return await call();
    } on PurchasesFailure catch (failure) {
      talker.warning('Purchases $step failed: ${failure.code}');
      rethrow;
    }
  }
}
