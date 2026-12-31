import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/purchases/report/purchase_confirmations_provider.dart';
import 'credits_provider.dart';

part 'credits_refresh_after_purchase_provider.g.dart';

/// Fetches the credits when the backend has confirmed a purchase. Reacts only
/// while something listens to it.
@Riverpod(keepAlive: true)
void creditsRefreshAfterPurchase(Ref ref) =>
    ref.listen(purchaseConfirmationsProvider, (_, _) {
      unawaited(ref.read(currentCreditsProvider.notifier).refresh());
    });
