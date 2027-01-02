import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_state.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/authentication.dart';
import '../../../../helpers/fakes/purchases_gateway.dart';
import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';

const networkFailure = PurchasesFailure('networkError');
const loadingAccount = PurchasesAccountState(
  isSdkUsable: false,
  subscription: SubscriptionLoading(),
);
const unavailableAccount = PurchasesAccountState(
  isSdkUsable: false,
  subscription: SubscriptionUnavailable(),
);

CustomerSubscription subscribed({required DateTime requestedAt}) =>
    CustomerSubscription(
      requestedAt: requestedAt,
      subscriptions: [
        StoreSubscription(
          store: SubscriptionStore.appStore,
          endsAt: requestedAt.add(const Duration(days: 10)),
        ),
      ],
    );

class PurchasesAccountSetup {
  final gateway = FakePurchasesGateway();
  late final ProviderContainer container;
  DateTime now = DateTime.utc(2026, 12, 10, 12);
  bool isSessionRejected = false;
  Future<ResponseBody> Function(RequestOptions request) answer = respondAsApi;

  Future<void> start({
    PurchasesGateway? purchasesGateway,
    Map<String, String> secureStorage = const {},
    Flavor? flavor,
    bool? debugBuild,
  }) async {
    container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      flavor: flavor,
      debugBuild: debugBuild,
      clock: Clock(() => now),
      purchasesGateway: purchasesGateway ?? gateway,
      secureStorage: {...secureStorage},
      overrides: [
        appForegroundProvider.overrideWithBuild((ref, notifier) => true),
      ],
    );
    recordAuthenticationRequests(
      container,
      respondFromAuth: (request) async => switch (request.uri.path) {
        tokenPath when isSessionRejected => ResponseBody.fromString('', 401),
        tokenPath => jsonResponse({'token': jsonWebTokenIssuedAt(now)}),
        _ => await respondAsAuth(request),
      },
      respondFromApi: (request) => answer(request),
    );
    container.listen(purchasesAccountProvider, (_, _) {});
  }

  Future<void> startRestored({Flavor? flavor, bool? debugBuild}) async {
    await start(
      secureStorage: storedSession(accountId),
      flavor: flavor,
      debugBuild: debugBuild,
    );
    await container.read(signedInAccountProvider.notifier).restore();
    await pumpEventQueue();
  }

  SignedInAccount session() => container.read(signedInAccountProvider.notifier);

  Future<void> signInAs(String id) async {
    answer = (_) async => jsonResponse({'id': id});
    await session().signInWithEmail(
      email: signInEmail,
      password: signInPassword,
    );
    await pumpEventQueue();
  }

  PurchasesAccountState state() => container.read(purchasesAccountProvider);

  Future<bool> refresh() =>
      container.read(purchasesAccountProvider.notifier).refresh();

  CustomerSubscription? lastFromServer() =>
      container.read(purchasesAccountProvider.notifier).lastFromServer;

  Future<void> returnToForeground() async {
    container.read(appForegroundProvider.notifier).state = false;
    await pumpEventQueue();
    container.read(appForegroundProvider.notifier).state = true;
    await pumpEventQueue();
  }

  Future<void> returnToNetwork() async {
    container.read(networkAvailableProvider.notifier).state = false;
    await pumpEventQueue();
    container.read(networkAvailableProvider.notifier).state = true;
    await pumpEventQueue();
  }

  PurchasesAccountState usableWith(CustomerSubscription subscription) =>
      PurchasesAccountState(
        isSdkUsable: true,
        subscription: subscription.statusAt(now)!,
      );

  String log() => logOf(container);
}
