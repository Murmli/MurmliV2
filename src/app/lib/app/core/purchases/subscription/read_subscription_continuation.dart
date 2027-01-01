import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../logging/talker_provider.dart';
import '../../time/clock_provider.dart';
import 'purchases_account_provider.dart';
import 'subscription_continuation.dart';

const _longestWait = Duration(seconds: 5);

/// Reads the subscription past the cache of the SDK and never throws because of
/// a failed read. Returns after five seconds at the latest, then with what the
/// last data from the server says; the read itself goes on and still updates
/// that data.
Future<SubscriptionContinuation> readSubscriptionContinuation(
  ProviderContainer container,
) async {
  final isFreshlyRead = await _refresh(container)
      .timeout(_longestWait, onTimeout: () => false);
  return subscriptionContinuationOf(
    container.read(purchasesAccountProvider.notifier).lastFromServer,
    isFreshlyRead: isFreshlyRead,
    now: container.read(appClockProvider).now(),
  );
}

Future<bool> _refresh(ProviderContainer container) async {
  final talker = container.read(talkerProvider);
  try {
    return await container.read(purchasesAccountProvider.notifier).refresh();
  } on Object catch (error) {
    talker.warning('Purchases refresh failed: ${error.runtimeType}');
    return false;
  }
}
