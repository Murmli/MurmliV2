import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../credits/providers/credits_provider.dart';
import '../../models/items/ai_pending_items.dart';
import 'shopping_item_repository_provider.dart';

part 'credits_refresh_after_refinement_provider.g.dart';

/// Fetches the credits when an item of any list no longer waits for the AI.
/// It subscribes to the stream itself, because Riverpod pauses a stream
/// provider that no visible widget listens to.
@Riverpod(keepAlive: true)
void creditsRefreshAfterRefinement(Ref ref) {
  AiPendingItems? previous;
  final subscription = ref
      .watch(shoppingItemRepositoryProvider)
      .watchAiPendingItems()
      .listen((items) {
        if (previous case final before? when _hasRefinedItem(before, items)) {
          unawaited(ref.read(currentCreditsProvider.notifier).refresh());
        }
        previous = items;
      });
  ref.onDispose(subscription.cancel);
}

// Accounts that share a list know its items under the same ids, and the state
// between two accounts may never be emitted.
bool _hasRefinedItem(AiPendingItems before, AiPendingItems after) =>
    before.accountId == after.accountId &&
    before.pendingIds.any(after.settledIds.contains);
