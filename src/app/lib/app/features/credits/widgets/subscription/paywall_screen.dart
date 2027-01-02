import 'package:material_ui/material_ui.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import '../../../../core/purchases/sdk/purchases_translation.dart';
import 'purchases_view_host.dart';

class PaywallScreen extends StatelessWidget {
  const PaywallScreen({super.key});

  @override
  Widget build(BuildContext context) => PurchasesViewHost(
    builder: (results, onDismiss) => PaywallView(
      displayCloseButton: true,
      onPurchaseCompleted: (customerInfo, _) =>
          results.complete(() => customerSubscriptionOf(customerInfo)),
      onPurchaseCancelled: results.cancel,
      onPurchaseError: (error) =>
          results.fail(purchasesFailureOf(error.code), isRestore: false),
      onRestoreCompleted: (customerInfo) =>
          results.complete(() => customerSubscriptionOf(customerInfo)),
      onRestoreError: (error) =>
          results.fail(purchasesFailureOf(error.code), isRestore: true),
      onDismiss: onDismiss,
    ),
  );
}
