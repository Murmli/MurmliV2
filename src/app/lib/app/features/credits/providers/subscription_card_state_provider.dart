import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../core/purchases/subscription/purchases_account_provider.dart';
import '../models/subscription/subscription_card_state.dart';
import '../models/subscription/subscription_card_state_of.dart';

part 'subscription_card_state_provider.g.dart';

@riverpod
SubscriptionCardState subscriptionCardState(Ref ref) => subscriptionCardStateOf(
  ref.watch(purchasesAccountProvider),
  ref.watch(purchaseReporterProvider),
);
