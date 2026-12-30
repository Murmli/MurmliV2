import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/time/clock_provider.dart';
import '../../shopping_list/views/sync_status/last_synced_label.dart';
import '../models/credits_state.dart';
import '../providers/credit_history_provider.dart';
import '../providers/credits_provider.dart';
import '../views/credits_view.dart';

class CreditsScreen extends HookConsumerWidget {
  const CreditsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final credits = ref.watch(currentCreditsProvider.notifier);
    final history = ref.watch(creditHistoryProvider.notifier);
    useEffect(() {
      unawaited(credits.refresh());
      return null;
    }, const []);
    final state = ref.watch(currentCreditsProvider);
    return CreditsView(
      state: state,
      fetchedAtLabel: switch (state) {
        CreditsAvailable(:final snapshot) => lastSyncedLabel(
          context.t,
          lastSyncedAt: snapshot.fetchedAt,
          now: ref.watch(appClockProvider).now(),
        ),
        CreditsUnread() || CreditsLoading() || CreditsUnavailable() => null,
      },
      history: ref.watch(creditHistoryProvider),
      onBack: () => unawaited(context.router.maybePop()),
      onRefresh: () => Future.wait([credits.refresh(), history.reload()]),
      onLoadOlderBookings: () => unawaited(history.loadOlder()),
    );
  }
}
