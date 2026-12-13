import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/navigation/subpage_header.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import 'feature_grid.dart';
import 'onboarding_step_layout.dart';
import 'start_tokens_chip.dart';

class SignInStepView extends StatelessWidget {
  const SignInStepView({
    required this.onBack,
    required this.signInOptions,
    required this.crashReportingSwitch,
    super.key,
  });

  final VoidCallback onBack;
  final Widget signInOptions;
  final Widget crashReportingSwitch;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.onboarding;
    final textTheme = TextTheme.of(context);
    final colors = context.colors;
    return OnboardingStepLayout(
      header: SubpageHeader(
        title: translations.signInTitle,
        backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: onBack,
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(translations.headline, style: textTheme.displaySmall),
          const SizedBox(height: AppSpacing.space8),
          Text(
            translations.subline,
            style: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.space20),
          const FeatureGrid(),
          const SizedBox(height: AppSpacing.space16),
          const StartTokensChip(),
        ],
      ),
      pinnedBottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          signInOptions,
          const SizedBox(height: AppSpacing.space8),
          crashReportingSwitch,
          const SizedBox(height: AppSpacing.space4),
          Text(
            translations.legalNote,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: colors.inkSecondary),
          ),
        ],
      ),
    );
  }
}
