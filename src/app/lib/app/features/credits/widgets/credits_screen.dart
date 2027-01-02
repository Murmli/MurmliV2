import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/account_status/current_account_status_provider.dart';
import '../../../core/lifecycle/app_foreground_provider.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/relative_time_label.dart';
import '../models/credits_state.dart';
import '../providers/credit_history_provider.dart';
import '../providers/credits_provider.dart';
import '../views/credits_view.dart';
import 'subscription/current_subscription_card.dart';
import 'subscription/refresh_subscription.dart';

class CreditsScreen extends HookConsumerWidget {
  const CreditsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final credits = ref.watch(currentCreditsProvider.notifier);
    final history = ref.watch(creditHistoryProvider.notifier);
    useEffect(() {
      unawaited(credits.refresh());
      // Changes the state of its providers at once, which a build must not do.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          unawaited(refreshSubscription(ref));
        }
      });
      return null;
    }, const []);
    // The return to the app can be on another day than the last build.
    ref.watch(appForegroundProvider);
    final state = ref.watch(currentCreditsProvider);
    return CreditsView(
      subscriptionCard: const CurrentSubscriptionCard(),
      state: state,
      fetchedAtLabel: switch (state) {
        CreditsAvailable(:final snapshot) => relativeTimeLabel(
          context.t,
          snapshot.fetchedAt,
          now: ref.watch(appClockProvider).now(),
        ),
        CreditsUnread() || CreditsLoading() || CreditsUnavailable() => null,
      },
      history: ref.watch(creditHistoryProvider),
      isRefundLocked:
          ref.watch(currentAccountStatusProvider)?.refundLocked ?? false,
      onBack: () => unawaited(context.router.maybePop()),
      onRefresh: () => Future.wait([
        credits.refresh(),
        history.reload(),
        refreshSubscription(ref),
      ]),
      onLoadOlderBookings: () => unawaited(history.loadOlder()),
    );
  }
}
