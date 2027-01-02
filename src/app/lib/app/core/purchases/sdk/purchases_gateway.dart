import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../subscription/customer_subscription.dart';
import 'purchases_failure.dart';
import 'purchases_translation.dart';

/// The only access to the purchases SDK. Every call throws only a
/// [PurchasesFailure] when the SDK fails. Apart from [isConfigured],
/// [configure] and [listen], calls before [configure] crash on iOS.
class PurchasesGateway {
  const PurchasesGateway();

  Future<bool> isConfigured() => _guard(() => Purchases.isConfigured);

  Future<void> configure({
    required String apiKey,
    required String accountId,
    required String languageCode,
  }) => _guard(() async {
    // By default the native SDKs write account ids to the system log.
    await Purchases.setLogHandler((_, _) {});
    await Purchases.configure(
      PurchasesConfiguration(apiKey)
        ..appUserID = accountId
        ..preferredUILocaleOverride = languageCode
        ..deviceIdentifierCollectionMode =
            DeviceIdentifierCollectionMode.manualOnly,
    );
  });

  /// After a failure the SDK keeps the previous customer.
  Future<CustomerSubscription> logIn(String accountId) => _guard(
    () async =>
        customerSubscriptionOf((await Purchases.logIn(accountId)).customerInfo),
  );

  Future<void> logOut() => _guard(Purchases.logOut);

  Future<bool> isAnonymous() => _guard(() => Purchases.isAnonymous);

  /// May answer from the cache of the SDK, however old it is.
  Future<CustomerSubscription> readSubscription() => _guard(
    () async => customerSubscriptionOf(await Purchases.getCustomerInfo()),
  );

  Future<CustomerSubscription> readFreshSubscription() => _guard(() async {
    await Purchases.invalidateCustomerInfoCache();
    return customerSubscriptionOf(await Purchases.getCustomerInfo());
  });

  Future<void> setLanguage(String languageCode) =>
      _guard(() => Purchases.overridePreferredUILocale(languageCode));

  /// Calls [onChange] at once when the SDK has already reported something, even
  /// if that belongs to an earlier customer. The result ends the listening.
  void Function() listen(void Function(CustomerSubscription) onChange) {
    void listener(CustomerInfo customerInfo) =>
        onChange(customerSubscriptionOf(customerInfo));
    Purchases.addCustomerInfoUpdateListener(listener);
    return () => Purchases.removeCustomerInfoUpdateListener(listener);
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (error) {
      throw purchasesFailureOf(PurchasesErrorHelper.getErrorCode(error));
    }
  }
}
