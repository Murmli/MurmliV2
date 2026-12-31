import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/components/lists/card_group.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../../credits/models/credits_state.dart';
import '../../credits/providers/credits_provider.dart';
import '../../credits/views/credit_balance_appearance.dart';
import '../../credits/views/credit_texts.dart';

class CreditsCard extends HookConsumerWidget {
  const CreditsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Scrolling the card out of view and back is no new opening of the page.
    useAutomaticKeepAlive();
    final notifier = ref.watch(currentCreditsProvider.notifier);
    useEffect(() {
      unawaited(notifier.refresh());
      return null;
    }, const []);
    final translations = context.t;
    final credits = switch (ref.watch(currentCreditsProvider)) {
      final CreditsAvailable available => available,
      CreditsUnread() || CreditsLoading() || CreditsUnavailable() => null,
    };
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.bolt_rounded,
          title: translations.credits.title,
          semanticsValue: credits == null
              ? null
              : spokenCreditBalance(translations, credits),
          trailing: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.space4,
              children: [
                if (credits != null)
                  Text(
                    creditAmountLabel(
                      translations,
                      credits.snapshot.credits.balance,
                    ),
                    style: TextStyle(
                      color: creditBalanceColor(context.colors, credits),
                    ),
                  ),
                const Icon(Symbols.chevron_right_rounded),
              ],
            ),
          ),
          onTap: () => unawaited(context.router.push(const CreditsRoute())),
        ),
      ],
    );
  }
}
