import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/purchases/subscription/purchases_account_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../providers/subscription_card_state_provider.dart';
import '../../views/subscription/subscription_card.dart';
import 'refresh_subscription.dart';

class CurrentSubscriptionCard extends ConsumerWidget {
  const CurrentSubscriptionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void retry() => unawaited(refreshSubscription(ref));
    void open(PageRouteInfo<Object?> route) {
      if (ref.read(purchasesAccountProvider).isSdkUsable) {
        unawaited(context.router.push(route));
      } else {
        retry();
      }
    }

    return SubscriptionCard(
      state: ref.watch(subscriptionCardStateProvider),
      onSubscribe: () => open(const PaywallRoute()),
      onManage: () => open(const CustomerCenterRoute()),
      onRetry: retry,
    );
  }
}
