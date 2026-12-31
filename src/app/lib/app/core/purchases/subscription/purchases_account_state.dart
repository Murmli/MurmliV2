import 'package:dart_mappable/dart_mappable.dart';

import 'subscription_status.dart';

part 'purchases_account_state.mapper.dart';

@MappableClass()
class PurchasesAccountState with PurchasesAccountStateMappable {
  const PurchasesAccountState({
    required this.isSdkUsable,
    required this.subscription,
  });

  /// Whether the SDK is configured and runs under the signed-in account. While
  /// `false`, a purchase could go to another account.
  final bool isSdkUsable;
  final SubscriptionStatus subscription;

  /// Leaves out the purchase data of [subscription], which the generated text
  /// would contain.
  @override
  String toString() =>
      'PurchasesAccountState(isSdkUsable: $isSdkUsable, '
      'subscription: $subscription)';
}
