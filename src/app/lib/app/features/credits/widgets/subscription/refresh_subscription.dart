import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../core/purchases/subscription/purchases_account_provider.dart';

/// Completes when the subscription has been read, with any result.
Future<void> refreshSubscription(WidgetRef ref) {
  ref.read(purchaseReporterProvider.notifier).reportNow();
  return ref.read(purchasesAccountProvider.notifier).refresh();
}
