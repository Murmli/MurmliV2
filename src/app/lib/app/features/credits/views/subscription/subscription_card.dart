import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/subscription/subscription_card_state.dart';

class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({
    required this.state,
    required this.onSubscribe,
    required this.onManage,
    required this.onRetry,
    super.key,
  });

  final SubscriptionCardState state;
  final VoidCallback onSubscribe;
  final VoidCallback onManage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    const chevron = Icon(Symbols.chevron_right_rounded);
    const progress = ExcludeSemantics(
      child: CompactProgressIndicator(
        size: CompactProgressIndicatorSize.medium,
      ),
    );
    final texts = context.t.credits.subscription.card;
    final (title, hint, trailing, onTap) = switch (state) {
      SubscriptionCardTakesLonger() => (
        texts.takesLonger.title,
        texts.takesLonger.hint,
        chevron,
        onManage,
      ),
      SubscriptionCardConfirming() => (
        texts.confirming.title,
        texts.confirming.hint,
        progress,
        null,
      ),
      SubscriptionCardUnavailable() => (
        texts.unavailable.title,
        texts.unavailable.hint,
        const Icon(Symbols.refresh_rounded),
        onRetry,
      ),
      SubscriptionCardLoading() => (texts.loading, null, progress, null),
      SubscriptionCardRunning(:final isCancelled, :final endsOrRenewsAt) => (
        isCancelled ? texts.cancelled : texts.active,
        switch (endsOrRenewsAt?.toLocal()) {
          null => null,
          final date when isCancelled => texts.endsAt(date: date),
          final date => texts.renewsAt(date: date),
        },
        chevron,
        onManage,
      ),
      SubscriptionCardNone() => (texts.none, null, chevron, onSubscribe),
    };
    return CardGroup(
      children: [
        MergeSemantics(
          child: Semantics(
            liveRegion: true,
            child: ListEntry(
              icon: Symbols.card_membership_rounded,
              title: title,
              subtitle: hint,
              trailing: trailing,
              onTap: onTap,
            ),
          ),
        ),
      ],
    );
  }
}
