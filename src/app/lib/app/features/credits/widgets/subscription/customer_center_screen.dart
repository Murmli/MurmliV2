import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import '../../../../core/purchases/sdk/purchases_translation.dart';
import '../../../../core/purchases/subscription/purchases_account_provider.dart';
import 'purchases_view_host.dart';

class CustomerCenterScreen extends ConsumerWidget {
  const CustomerCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PurchasesViewHost(
    // The person may have cancelled the subscription there.
    onClosed: () =>
        unawaited(ref.read(purchasesAccountProvider.notifier).refresh()),
    builder: (results, onDismiss) => CustomerCenterView(
      onRestoreCompleted: (customerInfo) =>
          results.complete(() => customerSubscriptionOf(customerInfo)),
      onRestoreFailed: (error) =>
          results.fail(purchasesFailureOf(error.code), isRestore: true),
      onPromotionalOfferSucceeded: (customerInfo, _, _) =>
          results.complete(() => customerSubscriptionOf(customerInfo)),
      onDismiss: onDismiss,
    ),
  );
}
