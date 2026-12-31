import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/ink_outset.dart';
import '../../../ui_kit/components/tap_target.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/credits_state.dart';
import 'credit_balance_appearance.dart';
import 'credit_texts.dart';

/// For the end of a line: its content stands on the end edge, and the gap to
/// what comes before is part of the button. Needs a [Material] ancestor for
/// its ink response.
class CreditBalanceButton extends StatelessWidget {
  const CreditBalanceButton({
    required this.state,
    required this.onTap,
    super.key,
  });

  final CreditsState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final credits = switch (state) {
      final CreditsAvailable available => available,
      CreditsUnread() || CreditsLoading() || CreditsUnavailable() => null,
    };
    return InkOutset(
      child: TapTarget(
        semanticLabel: credits == null
            ? translations.credits.withoutBalance
            : spokenCreditBalance(translations, credits),
        semanticHint: translations.credits.openDetails,
        onTap: onTap,
        child: Padding(
          padding: InkOutset.contentPadding.add(
            const EdgeInsetsDirectional.only(start: AppSpacing.space8),
          ),
          child: ConstrainedBox(
            // The ink outset does not take taps, so the minimum size has to
            // come from the content and the gap.
            constraints: const BoxConstraints(
              minWidth: kMinInteractiveDimension - AppSpacing.space8,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              widthFactor: 1,
              heightFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.space4,
                children: [
                  Icon(
                    Symbols.bolt_rounded,
                    size: AppIconSize.small,
                    color: colors.primaryText,
                  ),
                  if (credits != null)
                    Text(
                      creditAmountLabel(
                        translations,
                        credits.snapshot.credits.balance,
                      ),
                      maxLines: 1,
                      style: TextTheme.of(context).labelLarge?.copyWith(
                        color: creditBalanceColor(colors, credits),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
